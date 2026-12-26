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

# Die Messung speichert nur Zaehler. Keine Eventtexte im Diagnosezustand.
our @intAtA;
my $diagHash=sub {
    require Digest::SHA;
    my $bytes=$_[0]//'';
    utf8::encode($bytes) if utf8::is_utf8($bytes);
    return Digest::SHA::sha256_hex($bytes);
};
my $resources=sub {
    my ($h,$dup)=@_;
    my $n=$h->{NAME};
    ($dup)=MSwitch_ResourceTimers(\@intAtA,$n) unless defined $dup;
    my $v=MSwitch_ResourceDevice($n,$dup);
    $v->{debugLog}=MSwitch_Log_Info($n);
    $v->{record}=ReadingsVal($n,'.Trigger_log','off') eq 'on'?1:0;
    $v->{mode}=AttrVal($n,'MSwitch_EventCollect','value') eq 'reading'?'reading':'value';
    $v->{histLimit}=AttrVal($n,'MSwitch_HistoryLimit',1000);
    $v->{histSize}=($h->{helper}{mswHistCount}//{})->{size}//0;
    $v->{history}=0 if $v->{histSize}<$v->{histLimit};
    return $v;
};
my $resourceIssues=sub {
    my ($v,$base)=@_;
    my @out;
    if(my $l=$v->{debugLog}){
        my ($current)=grep {!$_->{slot}} @{$l->{files}};
        if ($l->{problem} || ($current && $current->{size}>($l->{mb}||5)*1048576)){
            push @out,['DEBUG_LOGGROESSE','Debuglog',($current?$current->{size}:0).' Byte, '.($l->{problem}?'Rotation fehlgeschlagen':$l->{mb}?'Grenze ueberschritten':'unbegrenztes Log'),
                $l->{problem}?'Schreibrechte im Logverzeichnis und Sicherungsdatei pruefen.':'Logdateiverwaltung pruefen. Bei aktiver Grenze rotiert das Log beim naechsten Schreiben.'];
        }
    }
    my $state=$v->{record}?'aktiv':'aus';
    my $events="$v->{events} Eintraege, $v->{bytes} Byte, Grenze $v->{limit}. Aufzeichnung $state ($v->{mode}).";
    if ($v->{large}) {
        my $tip=$v->{record}
          ? 'Permanente Speicherung nach dem Einlernen abschalten. Die Liste und alle Trigger bleiben erhalten.'
          : 'Aufzeichnung ist bereits aus. Altbestand kann die Webansicht belasten. Vor manuellem Leeren die Konfiguration sichern und verwendete Trigger pruefen.';
        $tip.=' Beim erneuten Sammeln MSwitch_EventCollect reading fuer ein Beispiel pro Quelle und Reading nutzen.' if $v->{mode} eq 'value';
        $events.=' Sammelgrenze erreicht, keine neuen Beispiele.' if $v->{record} && $v->{events}>=$v->{limit};
        push @out,['EVENTLISTE_GROSS','Eventliste',$events,$tip];
    }
    if ($v->{duplicates}) {
        push @out,['TIMER_MEHRFACH','Zeitsteuerung',"$v->{duplicates} zusaetzliche Timer mit identischer Kennung.",
            'Zeit, Zweig und ID vergleichen, auch bei ARG und REPEAT. Doppelte Definitionen gezielt korrigieren, Timer neu berechnen und erneut testen. Keine pauschale Timerloeschung.'];
    }
    if ($v->{history}) {
        push @out,['HISTORIE_LIMIT','Historie',"$v->{histSize} Messreihen, Grenze $v->{histLimit}. Neue Reihen wurden ausgelassen.",
            'Bei all_events die Quellen per Whitelist einschraenken. Benoetigte Historien in Bedingungen pruefen. MSwitch_HistoryLimit nur bei ausreichendem Speicher erhoehen.'];
    }
    if ($base && $v->{events}-$base->{events}>=100 && !$v->{large}) {
        push @out,['EVENTLISTE_WACHSTUM','Eventliste',"Im Test von $base->{events} auf $v->{events} Eintraege gewachsen. $events",
           $v->{record}?'Quelle und wechselnde Messwerte pruefen. Nach dem Einlernen Speicherung abschalten oder MSwitch_EventCollect reading verwenden.':'Liste wurde veraendert. Aufzeichnung ist aktuell aus. Import und manuelle Ergaenzungen pruefen.'];
    }
    return @out;
};
$api->{ResourceIssues}=$resourceIssues;
my $resourceText=sub {
    my ($v,$base)=@_;
    return "Eventliste $base->{events} -> $v->{events} Eintraege ($base->{bytes} -> $v->{bytes} Byte). Aufzeichnung ".($v->{record}?'aktiv':'aus').", Modus $v->{mode}, Grenze $v->{limit}. Zusaetzliche Timer $v->{duplicates}.";
};
my $canStop=sub {my ($v)=@_;return $v->{record} && $v->{large}};
my $process=sub {
    my ($cpu,$sys)=times;
    my $rss;
    if (open my $f,'<','/proc/self/status') {while(<$f>){if(/^VmRSS:\s+(\d+)/){$rss=$1;last}}}
    return {cpu=>$cpu+$sys,rss=>$rss};
};
my $processText=sub {
    my ($run)=@_;my $a=$run->{process} or return '';
    my $b=$process->();
    my $msg=sprintf('FHEM insgesamt: %.2f s CPU-Zeit im Testfenster.',$b->{cpu}-$a->{cpu});
    $msg.=sprintf(' RSS %.1f -> %.1f MiB.',$a->{rss}/1024,$b->{rss}/1024) if defined $a->{rss} && defined $b->{rss};
    return $msg.' Keine Zuordnung zu einzelnen Devices oder Nachweis eines Speicherlecks.';
};


# Direkte Zielzweige. Keine FHEM-Abfragen nach Setlisten im Gesamttest.
my $targetPlan=sub {
    my ($h,$r,$a,$sig,$wanted)=@_;
    my $hex=$r->{'.Device_Affected_Details_new'}//'';
    return unless $hex=~/\A(?:[0-9a-f]{2})+\z/;
    my @rows=split /#\[ND\]/,MSwitch_Asc($hex),-1;
    my (%listed,%found,%group);
    $listed{$_}++ for split /,/,($r->{'.Device_Affected'}//'');
    for (@rows){my ($k)=split /#\[NF\]/,$_,2; ++$found{$k} if defined $k}
    for (split /\r?\n/,($a->{MSwitch_Device_Groups}//'')){my ($g)=split /->/; $group{$g}=1 if defined $g}
    my $plan;
    for my $row (@rows){
        my @f=split /#\[NF\]/,$row,-1;
        next unless @f>=19 && @f<=23 && $f[14]=~/\A\d+\z/ && $f[0]=~/\A([A-Za-z0-9_.-]+)-AbsCmd(\d+)\z/;
        my ($old,$slot)=($1,$2);
        next if defined($wanted) && $f[0] ne $wanted;
        next if exists($defs{$old}) || $group{$old} || $old=~/\A(?:FreeCmd|MSwitch_Self|no_device|undefined)\z/;
        next unless ($listed{$f[0]}//0)==1 && $found{$f[0]}==1 && grep {length && $_ ne 'no_action'} @f[1,2];
        $plan//={kind=>'target',sig=>$sig,uuid=>$h->{FUUID}//'',fields=>\@f,groups=>\%group,old=>$old,slot=>$slot,
            preview=>{field=>'target',branch=>$f[0],id=>$f[14],before=>$old,remaining=>0}};
        ++$plan->{preview}{remaining};
    }
    return $plan;
};
my $compatible=sub {
    my ($p,$id,$owner)=@_;
    return unless defined $id && $id=~/\A[A-Za-z0-9_.]+\z/ && exists $defs{$id} && !$p->{groups}{$id};
    return if $id eq $owner || $id=~/\A(?:MSwitch_Self|FreeCmd|global|no_device|MSwitch_Config)\z/;
    my $type=$defs{$id}{TYPE}//'';
    return if $type=~/\A(?:FileLog|DbLog|weblink|SVG|FHEMWEB|readingsGroup)\z/i;
    my $family=$p->{old}=~/^ECHO_/i?'echodevice':$p->{old}=~/^HUEDevice/i?'HUEDevice':$p->{old}=~/^MQTT2_/i?'MQTT2_DEVICE':$p->{old}=~/^HM_/i?'CUL_HM':'';
    return if $family && lc($family) ne lc($type);
    my $sets=eval {getAllSets($id)};return unless defined($sets) && length($sets);
    my %set;
    for(split /\s+/,$sets){my ($key,$spec)=split /:/,$_,2; $set{$key}=$spec//'' if defined $key}
    my @f=@{$p->{fields}};
    for my $side (1,2){
        my $c=$f[$side];next if !length($c) || $c eq 'no_action';
        return unless exists $set{$c};
        my $spec=$set{$c};my $arg=$f[$side+2];$arg=~s/#\[sp\]/ /g;
        next if $spec eq '' || $spec=~/\AtextField(?:-long)?\z/;
        if ($spec eq 'noArg'){return if length($arg);next}
        if ($spec=~/\Aslider,(-?[\d.]+),([\d.]+),(-?[\d.]+)\z/){
            my ($lo,$step,$hi)=($1,$2,$3);
            return unless $arg=~/\A-?\d+(?:\.\d+)?\z/ && $step>0 && $arg>=$lo && $arg<=$hi;
            my $x=($arg-$lo)/$step;return if abs($x-int($x+0.5))>0.000001;
        }else{return unless grep {$_ eq $arg} split /,/,$spec}
    }
    return 1;
};
my $targetAction=sub {
    my ($h,$r,$p,$op,$id)=@_;
    my $n=$h->{NAME};my $v=$p->{preview};my $old=$p->{old};my $branch=$v->{branch};
    return unless ($h->{FUUID}//'') eq $p->{uuid} && !exists($defs{$old});
    my @fields=@{$p->{fields}};
    if ($op eq 'options'){
        my (@choices,@refs);
        my %present=map {my $k=$_;$k=~s/-AbsCmd\d+$//;($k=>1)} split /,/,($r->{'.Device_Affected'}//'');
        for my $d (sort keys %defs){
            if (($defs{$d}{TYPE}//'') eq 'MSwitch' && $d ne $n && ReadingsVal($d,'.Device_Affected','')=~/(?:^|,)\Q$old\E-AbsCmd\d+(?:,|$)/){push @refs,$d}
            next unless $compatible->($p,$d,$n);
            my $alias=AttrVal($d,'alias','');
            my $why=lc($alias) eq lc($old)?'Alias entspricht dem alten Namen':lc($d) eq lc($old)?'Gleicher Name bis auf Groß- und Kleinschreibung':'';
            push @choices,{name=>$d,alias=>$alias,type=>$defs{$d}{TYPE},why=>$why,used=>$present{$d}//0};
        }
        $p->{offered}={map {$_->{name}=>($defs{$_->{name}}{FUUID}//'')} @choices};
        for(@fields){s/#\[sp\]/ /g;s/#\[nl\]/\n/g}
        return {device=>$n,status=>'options',choices=>\@choices,refs=>\@refs,fields=>\@fields};
    }
    return unless $p->{offered};
    my @list=split /,/,$r->{'.Device_Affected'},-1;
    my @rows=split /#\[ND\]/,MSwitch_Asc($r->{'.Device_Affected_Details_new'}),-1;
    my $new;
    if ($op eq 'replace'){
        return unless defined $id && exists $p->{offered}{$id} && $compatible->($p,$id,$n)
            && ($defs{$id}{FUUID}//'') eq $p->{offered}{$id};
        my %taken=map {$_=>1} @list;
        for(@rows){my ($k)=split /#\[NF\]/; $taken{$k}=1 if defined $k}
        my $slot=$p->{slot};++$slot while $taken{"$id-AbsCmd$slot"};
        $new="$id-AbsCmd$slot";
        for(@list){$_=$new if $_ eq $branch}
        for(@rows){s/\A\Q$branch\E(?=#\[NF\])/$new/}
    }elsif($op eq 'remove' && !defined($id)){
        @list=grep {$_ ne $branch} @list;
        @rows=grep {!/\A\Q$branch\E#\[NF\]/} @rows;
    }else{return}
    my $list=join(',',@list);$list='no_device' unless length $list;
    my $raw=join('#[ND]',@rows);
    my $hex=(grep {length} @rows) ? MSwitch_Hex($raw) : 'no_device';
    my $key='.Device_Affected_Details_new';
    my %next=(%$r,'.Device_Affected'=>$list,$key=>$hex);
    my (undef,$attrs,$sig)=MSwitch_Diag_ConfigSnapshot($h);
    return unless $sig eq $p->{sig};
    my ($summary)=MSwitch_Diag_ConfigScan($h,\%next,$attrs);
    return unless defined $summary;
    # Eigener, versionierter Rücksetzpunkt im nativen Einzelbackupformat.
    require File::Path;require File::Spec;require File::Temp;
    return unless $n=~/\A[\w.-]+\z/;
    my $dir=File::Spec->catdir(AttrVal('global','backupdir','restoreDir'),'MSwitch','Level8');
    File::Path::make_path($dir,{mode=>0700}) unless -d $dir;
    my $backup=MSwitch_Backup_SaveDevice($h,'rename');
    return unless $backup && index(MSwitch_Asc($backup),'#S .Device_Affected -> ')>=0 && index(MSwitch_Asc($backup),'#S .Device_Affected_Details_new -> ')>=0;
    my $file=MSwitch_Backup_Version($dir,$n,$backup) or return;
    MSwitch_Make_Undo($h);
    $p->{hex}=$hex;$p->{list}=$list;$p->{backup}=$file;
    $v->{after}=$new//'Befehlszweig gelöscht';
    return 1;
};

# Direkter Zweigeditor: nur statische Level-8-Prüfung bei Bedarf.
# Die Vorschau bindet Auswahl und Konfigurationsstand an genau einen Zweig.
$api->{TargetEditor}=sub {
    my ($h,$n,undef,$branch,$op,$proof,$choice)=@_;
    my $stale=MSwitch_UI_JSON({device=>$n,status=>'stale'});
    return $stale unless defined($branch) && $branch=~/\A[A-Za-z0-9_.-]+-AbsCmd\d+\z/
        && $n ne 'MSwitch_Config' && $defs{$n}==$h && !MSwitch_Diag_OnceLocked()
        && !MSwitch_Ext_Active('test') && ($data{MSwitch}{runningbackup}//'') ne 'ja'
        && !$h->{helper}{mswRefreshBusy} && ($h->{helper}{mode}//'') ne 'absorb';
    my ($r,$a,$sig)=MSwitch_Diag_ConfigSnapshot($h);
    my $p=$targetPlan->($h,$r,$a,$sig,$branch) or return $stale;
    my $stamp=sub {
        my ($target)=@_;
        return $diagHash->(join("\0",$sig,$n,$p->{uuid},$branch,$target//'',defined($target)?($defs{$target}{FUUID}//''):''));
    };
    if (@_==5 && $op eq 'options'){
        my $result=eval {$targetAction->($h,$r,$p,'options')};
        return $stale unless ref($result) eq 'HASH';
        $result->{removeProof}=$stamp->(undef);
        $_->{proof}=$stamp->($_->{name}) for @{$result->{choices}};
        return MSwitch_UI_JSON($result);
    }
    return $stale unless ((@_==6 && $op eq 'remove') ||
        (@_==7 && $op eq 'replace' && defined($choice) && exists $defs{$choice}))
        && defined($proof) && $proof eq $stamp->($choice);
    $p->{offered}=defined($choice)?{$choice=>($defs{$choice}{FUUID}//'')}:{};
    # Gleicher Schreibpfad mit Sicherung und erneuter Prüfung. Berichte anderer
    # Geräte sowie die Freigabe der letzten Einzeldiagnose bleiben getrennt.
    my $id='editor-'.substr($proof,0,12);
    local $MSwitch_Diag_Repair=$p;
    local $MSwitch_Diag_OnceLast={device=>$n,runId=>$id,jumpOnce=>1,repair=>$p->{preview},report=>''};
    return MSwitch_Diag_Apply($h,$n,'diag8Apply',$id,$op,defined($choice)?($choice):());
};

$api->{Apply}=sub {
    # Vorher: neu
        my ($h,$n,undef,$id,$op,$choice)=@_;
        my $last=$MSwitch_Diag_OnceLast;
        my $err=MSwitch_UI_JSON({device=>$n,status=>'stale'});
        my $target=$MSwitch_Diag_Repair && ($MSwitch_Diag_Repair->{kind}//'') eq 'target';
        return $err unless ($target ? (@_==5 || @_==6) : @_==4) && !MSwitch_Diag_OnceLocked() && $last && $MSwitch_Diag_Repair
            && $last->{repair} && $last->{device} eq $n && ($last->{repair}{token}//$last->{runId}) eq $id
            && $defs{$n}==$h && (MSwitch_Diag_OnceEligible($n) || ($target && $last->{jumpOnce}))
            && ($data{MSwitch}{runningbackup}//'') ne 'ja' && !$h->{helper}{mswTestRun}
            && !$h->{helper}{mswRefreshBusy} && ($h->{helper}{mode}//'') ne 'absorb';
        my ($r,$attrs,$sig)=MSwitch_Diag_ConfigSnapshot($h);
        return $err unless $sig eq $MSwitch_Diag_Repair->{sig};
        my $storage=($MSwitch_Diag_Repair->{kind}//'') eq 'storage';
        my $key=$storage?'.Trigger_log':'.Device_Affected_Details_new';
        return $err if MSwitch_Ext_Active('test');
        my $pending=$MSwitch_Diag_Repair;
        if ($target) {
            my $action=eval {$targetAction->($h,$r,$pending,$op,$choice)};
            return MSwitch_UI_JSON({device=>$n,status=>'failed'}) if $@;
            return $err unless $action;
            return MSwitch_UI_JSON($action) if ref($action);
        }
        if ($storage) {
            my $v=$resources->($h);
            return $err unless $canStop->($v) && $v->{events}==$MSwitch_Diag_Repair->{events}
                && $diagHash->(ReadingsVal($n,'.Device_Events','')) eq $MSwitch_Diag_Repair->{listHash}
                && $v->{bytes}==$MSwitch_Diag_Repair->{bytes} && ($h->{FUUID}//'') eq $MSwitch_Diag_Repair->{uuid};
        }
        my $old=ReadingsVal($n,$key,'');
        my $plan=$last->{repair};
        my $new=$MSwitch_Diag_Repair->{hex};
        my $step=($MSwitch_Diag_Repair->{step}//0)+1;
        $MSwitch_Diag_Repair=undef;
        delete $last->{repair};
        # Nur das verifizierte Feld aendert sich. Keine Events oder neuen Assoziationen.
        my $ok=eval {
            if($target){
                readingsSingleUpdate($h,'.Device_Affected',$pending->{list},0);
                die unless ReadingsVal($n,'.Device_Affected','') eq $pending->{list};
            }
            readingsSingleUpdate($h,$key,$new,0);
            die unless ReadingsVal($n,$key,'') eq $new;
            1;
        };
        if (!$ok) {
            eval {readingsSingleUpdate($h,'.Device_Affected',$r->{'.Device_Affected'},0)} if $target;
            eval { readingsSingleUpdate($h,$key,$old,0) } if ReadingsVal($n,$key,'') eq $new;
            return MSwitch_UI_JSON({device=>$n,status=>'failed'});
        }
        delete $data{MSwitch}{$n}{Device_Affected_Details};
        delete $data{MSwitch}{$n}{TCond};
        delete $h->{helper}{mswConfigDiag};
        my $scan='';
        if($target){
            delete $h->{helper}{$_} for qw(config eventtoid);
            eval {MSwitch_UpdateAssociations($h)};
            ($scan)=eval {my ($rr,$aa)=MSwitch_Diag_ConfigSnapshot($h);MSwitch_Diag_ConfigScan($h,$rr,$aa)};
            $scan||='Nachprüfung fehlgeschlagen';
        }
        # Jeder Schritt bekommt eine eigene Kennung. Alte Klicks bleiben wirkungslos.
        my $next=eval {
            my ($current,$a,$signature)=MSwitch_Diag_ConfigSnapshot($h);
            my %expected=%$r;
            $expected{$key}=$new unless $storage;
            $expected{'.Device_Affected'}=$pending->{list} if $target;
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
        my $where=$target?"Zweig $plan->{branch} (ID $plan->{id})":$storage?'Permanente Eventspeicherung (.Trigger_log), Liste und Trigger unveraendert':"Zweig $plan->{branch} (ID $plan->{id}) CMD$plan->{cmd} | $plan->{field}";
        my $entry="$stamp [8] AUTOKORREKTUR $step | $n | $last->{runId} | $where | gespeichert".
            "\n  Vorher: $plan->{before}\n  Nachher: $plan->{after}\n  Weitere Korrekturvorschläge: ".($next ? $next->{preview}{remaining} : 0);
        $entry.="\n  Erlernte Regel: $plan->{rule} | verifizierte Beispiele: ".($plan->{evidence}//0) if ($plan->{source}//'') eq 'learned';
        if ($next && ($next->{preview}{source}//'') eq 'learned') {
            $entry.="\n  Naechster Vorschlag: erlernte Regel $next->{preview}{rule} | Bestaetigung erforderlich.";
        }
        $entry.="\n  Rücksetzpunkt: $pending->{backup}\n  Nachprüfung: $scan" if $target;
        my $logged=eval {
            local $data{MSwitch}{Log}=$n;
            local $h->{helper}{aktivelog}='off';
            MSwitch_Log_WriteDevice($h,$entry,$target && $last->{jumpOnce});
        };
        $entry.="\n  WARNUNG: Schreiben ins Device-Log fehlgeschlagen." unless $logged;
        $last->{report}.="\n$entry\n";
        return MSwitch_UI_JSON({device=>$n,status=>'applied',repair=>$last->{repair},entry=>$entry,report=>$last->{report}});
};

# Lernbare, begrenzte Transformationen. Der Speicher enthaelt nur Regel-IDs
# und Hashes, niemals Perl, Regex, Rohwerte oder Device-Namen.
# Neue IDs werden erst nach zwei verschiedenen, verifizierten Beispielen aktiv.
my %ruleIds=map {$_=>1} qw(delay_pad_hour delay_seconds_short_hour delay_seconds_long_hour delay_integer_decimal);
my $ruleOptions=sub {
    my ($x,$mode)=@_;
    return () unless $mode =~ /\Adelay[012]\z/ && length($x)<=32;
    my @out;
    if ($x =~ /\A([0-9]):([0-5][0-9]):([0-5][0-9])\z/) {
        my ($h,$m,$s)=($1,$2,$3);
        push @out,['delay_pad_hour',sprintf('%02d:%02d:%02d',$h,$m,$s)];
        push @out,['delay_seconds_short_hour',sprintf('%d',$h*3600+$m*60+$s)] if $h || $m || $s;
    }
    if ($x =~ /\A([0-9]{3}):([0-5][0-9]):([0-5][0-9])\z/) {
        push @out,['delay_seconds_long_hour',sprintf('%d',$1*3600+$2*60+$3)];
    }
    if ($x =~ /\A([0-9]{1,9})\.0{1,8}\z/ && $1>0) {
        push @out,['delay_integer_decimal',sprintf('%d',$1)];
    }
    return @out;
};
my $ruleSignature=sub {
    my ($r,$a)=@_;
    # Gleiche Laengenrahmung wie ConfigSnapshot, dann nur der Hash.
    return $diagHash->(join '',map {my $v=$_->[1]//''; length($_->[0]).':'.$_->[0].length($v).':'.$v}
        (map {["R:$_",$r->{$_}]} sort keys %$r),(map {["A:$_",$a->{$_}]} sort keys %$a));
};
my $ruleFindingsHash=sub {
    my ($lines)=@_;
    return $diagHash->(join "\n",sort map {
        my ($sev,$code,$where)=split / \| /,$_,4;
        join('|',$sev,$code,$where//'')
    } @$lines);
};
my $rulePath=sub {
    require File::Spec;
    return File::Spec->catfile(AttrVal('global','modpath','.'),'log','MSwitch_Diag8_Rules.json');
};
my $ruleRead=sub {
    my ($file)=@_;
    require JSON::PP;
    require Fcntl;
    my $empty={version=>1,rules=>{},pending=>{}};
    return $empty unless -e $file || -l $file;
    sysopen(my $fh,$file,Fcntl::O_RDONLY()|Fcntl::O_NOFOLLOW()|Fcntl::O_NONBLOCK()) or die 'Regelspeicher nicht lesbar';
    my @st=stat($fh);
    die 'Regelspeicher: ungueltige Datei' unless -f $fh && @st && $st[4]==$> && $st[3]==1 && $st[7]<=131072;
    binmode($fh);
    my $buf='';
    while (length($buf)<=131072) {
        my $n=read($fh,my $chunk,4096); die 'Regelspeicher: Lesefehler' unless defined $n;
        last unless $n; $buf.=$chunk;
    }
    close $fh or die 'Regelspeicher: Lesefehler';
    die 'Regelspeicher: Groessenlimit' if length($buf)>131072;
    my $old=JSON::PP->new->utf8->max_depth(10)->decode($buf);
    die 'Regelspeicher: falsches Format' unless ref($old) eq 'HASH' && ($old->{version}//0)==1 && ref($old->{rules}) eq 'HASH' && ref($old->{pending}) eq 'HASH';
    for my $id (keys %ruleIds) {
        my $e=$old->{rules}{$id};
        next unless ref($e) eq 'HASH' && ref($e->{examples}) eq 'ARRAY';
        my %seen;
        my @ex=grep {defined($_) && !ref($_) && /\A[0-9a-f]{64}\z/ && !$seen{$_}++} @{$e->{examples}};
        splice(@ex,4) if @ex>4;
        $empty->{rules}{$id}={examples=>\@ex} if @ex;
    }
    my $now=time;
    for my $key (keys %{$old->{pending}}) {
        next unless $key =~ /\A[0-9a-f]{64}\z/;
        my $e=$old->{pending}{$key};
        next unless ref($e) eq 'HASH' && ($e->{at}//'') =~ /\A[0-9]{1,12}\z/ && $e->{at}<=$now+86400 && $now-$e->{at}<=30*86400 && ref($e->{items}) eq 'ARRAY';
        my @items;
        for my $x (@{$e->{items}}) {
            next unless ref($x) eq 'HASH' && $ruleIds{$x->{rule}//''} && ($x->{after}//'') =~ /\A[0-9a-f]{64}\z/ && ($x->{example}//'') =~ /\A[0-9a-f]{64}\z/ && ($x->{findings}//'') =~ /\A[0-9a-f]{64}\z/;
            push @items,{rule=>$x->{rule},after=>$x->{after},example=>$x->{example},findings=>$x->{findings}};
            last if @items>=4;
        }
        $empty->{pending}{$key}={at=>0+$e->{at},items=>\@items} if @items;
    }
    my @keys=sort {$empty->{pending}{$b}{at}<=>$empty->{pending}{$a}{at} || $a cmp $b} keys %{$empty->{pending}};
    if (@keys>64) { delete $empty->{pending}{$_} for @keys[64..$#keys]; }
    return $empty;
};
my $ruleWrite=sub {
    my ($file,$store)=@_;
    require IO::Handle;
    my @keys=sort {$store->{pending}{$b}{at}<=>$store->{pending}{$a}{at} || $a cmp $b} keys %{$store->{pending}};
    if (@keys>64) { delete $store->{pending}{$_} for @keys[64..$#keys]; }
    my $payload=JSON::PP->new->canonical->utf8->max_depth(10)->encode($store);
    die 'Regelspeicher: Groessenlimit' if length($payload)>131072;
    my $tmp=$file.'.tmp';
    if (-e $tmp || -l $tmp) {
        my @st=lstat($tmp);
        die 'Regelspeicher: ungueltige Tempdatei' unless @st && !-l _ && -f _ && $st[4]==$> && $st[3]==1;
        unlink($tmp) or die 'Regelspeicher: Tempdatei nicht loeschbar';
    }
    sysopen(my $fh,$tmp,Fcntl::O_WRONLY()|Fcntl::O_CREAT()|Fcntl::O_EXCL()|Fcntl::O_NOFOLLOW(),0600) or die 'Regelspeicher: Tempdatei nicht anlegbar';
    my $ok=eval {
        binmode($fh); print {$fh} $payload or die 'Regelspeicher: Schreibfehler';
        $fh->flush or die 'Regelspeicher: Flushfehler';
        $fh->sync or die 'Regelspeicher: Syncfehler';
        close($fh) or die 'Regelspeicher: Schliessfehler';
        rename($tmp,$file) or die 'Regelspeicher: Austauschfehler';
        1;
    };
    if (!$ok) {my $err=$@; close($fh) if defined(fileno($fh)); unlink($tmp); die $err;}
};
my $ruleCandidates=sub {
    my ($h,$r,$a,$enabled,$limit)=@_;
    return [] if $limit<1;
    my $hex=$r->{'.Device_Affected_Details_new'}//'';
    return [] unless length($hex)<=524288 && $hex =~ /\A(?:[0-9a-f]{2})+\z/;
    my @rows=split /#\[ND\]/,MSwitch_Asc($hex),-1;
    my (%listed,%found);
    $listed{$_}++ for split /,/,($r->{'.Device_Affected'}//'');
    for (@rows) {my ($key)=split /#\[NF\]/,$_,2; $found{$key}++ if defined $key;}
    # Billige Vorauswahl, um in normalen Devices keinen zweiten Scan auszufuehren.
    my $hasPossible=0;
    for my $row (@rows) {
        my @f=split /#\[NF\]/,$row,-1;
        next unless @f==23;
        for my $j (7,8) {
            next if $f[$j-6] eq '' || $f[$j-6] eq 'no_action';
            for my $opt ($ruleOptions->($f[$j],$f[$j-2])) {
                $hasPossible=1 if !defined($enabled) || $enabled->{$opt->[0]};
            }
        }
        last if $hasPossible;
    }
    return [] unless $hasPossible;
    my ($before,$lines)=MSwitch_Diag_ConfigScan($h,$r,$a);
    return [] if @$lines>=200 || $before !~ /FEHLER [1-9]/;
    my %base;
    for (@$lines) {my ($sev,$code,$where)=split / \| /,$_,4; ++$base{join('|',$sev,$code,$where//'')};}
    my @valid;
    my $attempts=0;
    ROW: for my $row (@rows) {
        my @f=split /#\[NF\]/,$row,-1;
        next unless @f==23 && $f[0]=~/\A[\w.-]+-AbsCmd\d+\z/ && $f[14]=~/\A\d+\z/;
        next unless ($listed{$f[0]}//0)==1 && $found{$f[0]}==1;
        for my $j (7,8) {
            next if $f[$j-6] eq '' || $f[$j-6] eq 'no_action';
            my $cmd=$j-6;
            my $location="Zweig $f[0] (ID $f[14]) CMD$cmd";
            my $expected=join('|','FEHLER','DELAY_FORMAT',$location);
            next unless $base{$expected};
            my @options=$ruleOptions->($f[$j],$f[$j-2]);
            if (defined $enabled && @options==2 && ($enabled->{$options[1][0]}//0)>($enabled->{$options[0][0]}//0)) { @options=reverse @options; }
            for my $opt (@options) {
                my ($rule,$value)=@$opt;
                next if defined($enabled) && !$enabled->{$rule};
                last ROW if ++$attempts>$limit;
                my @changed=@f; $changed[$j]=$value;
                my %next=%$r;
                $next{'.Device_Affected_Details_new'}=MSwitch_Hex(join('#[ND]',map {$_ eq $row ? join('#[NF]',@changed) : $_} @rows));
                my (undef,$after) = MSwitch_Diag_ConfigScan($h,\%next,$a);
                next if @$after>=200;
                my %delta=%base;
                for (@$after) {my ($sev,$code,$where)=split / \| /,$_,4; --$delta{join('|',$sev,$code,$where//'')};}
                next unless ($delta{$expected}//0)==1 && !grep {$_ ne $expected && $delta{$_}!=0} keys %delta;
                push @valid,{rule=>$rule,after=>$ruleSignature->(\%next,$a),example=>$diagHash->($rule.':'.$f[$j]),findings=>$ruleFindingsHash->($after),
                    preview=>{branch=>$f[0],id=>$f[14],cmd=>$cmd,field=>'delay',code=>'DELAY_FORMAT',before=>$f[$j],after=>$value,source=>'learned',rule=>$rule},
                    hex=>$next{'.Device_Affected_Details_new'}};
                last ROW if @valid>=4;
                last if defined $enabled; # Nur ein Vorschlag pro Feld, alternative Darstellungen nicht doppelt zaehlen.
            }
        }
    }
    return \@valid;
};
my $ruleObserve=sub {
    my ($h,$r,$a,$signature)=@_;
    require Fcntl;
    my $file=$rulePath->();
    my $key=$diagHash->($h->{NAME});
    # Keine Schreibvorgaenge fuer Devices ohne passenden Befund oder offene Probe.
    my $possible=$ruleCandidates->($h,$r,$a,undef,8);
    my $current=$ruleRead->($file);
    return [] unless @$possible || exists($current->{pending}{$key});
    sysopen(my $lock,$file.'.lock',Fcntl::O_RDWR()|Fcntl::O_CREAT()|Fcntl::O_NOFOLLOW()|Fcntl::O_NONBLOCK(),0600) or die 'Regelspeicher: Sperre nicht verfuegbar';
    my @st=stat($lock);
    die 'Regelspeicher: ungueltige Sperre' unless -f $lock && @st && $st[4]==$> && $st[3]==1;
    flock($lock,Fcntl::LOCK_EX()|Fcntl::LOCK_NB()) or die 'Regelspeicher: paralleler Schreibvorgang';
    my $store=$ruleRead->($file);
    my @messages;
    my $actual=$ruleSignature->($r,$a);
    if (my $previous=delete $store->{pending}{$key}) {
        my $findings;
        for my $sample (@{$previous->{items}}) {
            next unless $sample->{after} eq $actual;
            if (!defined $findings) {
                my (undef,$lines)=MSwitch_Diag_ConfigScan($h,$r,$a);
                last if @$lines>=200;
                $findings=$ruleFindingsHash->($lines);
            }
            next unless $findings eq $sample->{findings};
            my $e=$store->{rules}{$sample->{rule}} //= {examples=>[]};
            next if grep {$_ eq $sample->{example}} @{$e->{examples}};
            next if @{$e->{examples}}>=4;
            push @{$e->{examples}},$sample->{example};
            my $n=scalar @{$e->{examples}};
            push @messages,"LERNREGEL | $sample->{rule} | $n verschiedene verifizierte Beispiele".($n>=2?' | Vorschlaege freigegeben, nur nach Bestaetigung':' | weiteres Beispiel erforderlich');
        }
    }
    if (@$possible) {
        $store->{pending}{$key}={at=>time,items=>[map {+{rule=>$_->{rule},after=>$_->{after},example=>$_->{example},findings=>$_->{findings}}} @$possible]};
    }
    $ruleWrite->($file,$store);
    return \@messages;
};

my $branchPlan=sub {
    # Vorher: neu
    my ($h,$r,$a,$sig)=@_;
    my $hex=$r->{'.Device_Affected_Details_new'}//'';
    return unless $hex =~ /\A(?:[0-9a-f]{2})+\z/;
    my @rows=split /#\[ND\]/,MSwitch_Asc($hex),-1;
    my (%listed,%found);
    $listed{$_}++ for split /,/,($r->{'.Device_Affected'}//'');
    for (@rows) {my ($key)=split /#\[NF\]/,$_,2; $found{$key}++ if defined $key;}
    my ($plan,$chosen);
    my ($count,$attempts)=(0,0);
    my ($before,$beforeLines)=MSwitch_Diag_ConfigScan($h,$r,$a);
    return if @$beforeLines>=200;
    my ($errors,$warnings,$notes)=$before =~ /FEHLER (\d+) \| WARNUNG (\d+) \| HINWEIS (\d+)\z/;
    return unless $errors;
    --$errors;
    REPAIR_ROWS: for my $row (@rows) {
        next unless length $row;
        my @f=split /#\[NF\]/,$row,-1;
        next unless @f==23 && $f[0]=~/\A[\w.-]+-AbsCmd\d+\z/ && $f[14]=~/\A\d+\z/;
        next unless ($listed{$f[0]}//0)==1 && $found{$f[0]}==1;
        for my $j (9,10,7,8) {
            my $x=$f[$j];
            my ($replacement,$kind,$code,$cmd);
            if ($j>=9) {
                next unless length($x)<=1000 && $x=~/\A\(/ && ($x=~tr/(//)==1+($x=~tr/)//);
                my $numeric=qr/\[[A-Za-z0-9_.-]+:[A-Za-z0-9_.-]+:d\]/;
                my $clock=qr/(?:[01][0-9]|2[0-3]):[0-5][0-9]/;
                my $atom=qr/(?:$numeric *(?:==|!=|>=|<=|>|<) *(?:-?[0-9]+(?:\.[0-9]+)?|$numeric)|\[!?$clock-$clock\])/;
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
                ($replacement,$kind,$code,$cmd)=($x.')','condition','BEDINGUNG_KLAMMERN',$j-8);
            } else {
                # MSwitch_Time_ToSeconds verarbeitet exakt zwei Ziffern je Teil
                # arithmetisch. Nur diese unveraenderte Gesamtdauer normalisieren.
                next unless $f[$j-2] =~ /\Adelay[012]\z/ && $f[$j-6] ne '' && $f[$j-6] ne 'no_action';
                next unless $x =~ /\A(\d\d):(\d\d):(\d\d)\z/;
                my ($hh,$mm,$ss)=($1,$2,$3);
                next unless $mm>59 || $ss>59;
                my $total=$hh*3600+$mm*60+$ss;
                my $normal=$total<360000 ? sprintf('%02d:%02d:%02d',int($total/3600),int($total/60)%60,$total%60) : "$total";
                ($replacement,$kind,$code,$cmd)=($normal,'delay','DELAY_ZEIT',$j-6);
            }
            last REPAIR_ROWS if ++$attempts>20;
            my $candidate={branch=>$f[0],id=>$f[14],cmd=>$cmd,field=>$kind,code=>$code,before=>$x,after=>$replacement};
            my @changed=@f;
            $changed[$j]=$replacement;
            my @newrows=map { $_ eq $row ? join('#[NF]',@changed) : $_ } @rows;
            my %next=%$r;
            $next{'.Device_Affected_Details_new'}=MSwitch_Hex(join('#[ND]',@newrows));
            my ($after,$afterLines)=MSwitch_Diag_ConfigScan($h,\%next,$a);
            next unless $after =~ /FEHLER $errors \| WARNUNG $warnings \| HINWEIS $notes\z/;
            my %types;
            for (@$beforeLines) { my ($sev,$c,$where)=split / \| /,$_,4; ++$types{join('|',$sev,$c,$where//'')}; }
            for (@$afterLines) { my ($sev,$c,$where)=split / \| /,$_,4; --$types{join('|',$sev,$c,$where//'')}; }
            my $expected=join('|','FEHLER',$code,"Zweig $f[0] (ID $f[14]) CMD$cmd".($kind eq 'condition'?' Bedingung':''));
            next if ($types{$expected}//0)!=1 || grep { $_ ne $expected && $types{$_}!=0 } keys %types;
            ++$count;
            if (!$plan) {
                $plan=$candidate;
                $chosen=$next{'.Device_Affected_Details_new'};
            }
        }
    }
    # Erlernte Regeln sind nur ein weiterer Kandidatenlieferant. Dieselbe
    # Vorschau, Signatur und explizite Bestaetigung wie bei festen Regeln.
    my $learnLimit=0;
    if ($attempts<20) {
        my $learned=eval {
            my $memory=$ruleRead->($rulePath->());
            my %enabled=map {$_=>scalar @{$memory->{rules}{$_}{examples}}} grep {@{$memory->{rules}{$_}{examples}}>=2} keys %{$memory->{rules}};
            keys(%enabled) ? [$ruleCandidates->($h,$r,$a,\%enabled,20-$attempts),\%enabled] : undef;
        };
        if ($learned) {
            $learnLimit=1 if @{$learned->[0]}>=4;
            for my $item (@{$learned->[0]}) {
                ++$count;
                if (!$plan) {
                    $plan=$item->{preview}; $plan->{evidence}=$learned->[1]{$item->{rule}};
                    $chosen=$item->{hex};
                }
            }
        }
    }
    return unless $plan;
    $plan->{remaining}=$count;
    $plan->{limited}=1 if $attempts>20 || $learnLimit;
    return {sig=>$sig,preview=>$plan,hex=>$chosen};
};

$api->{RepairPlan}=sub {
    my ($h,$r,$a,$sig)=@_;
    my $plan=$branchPlan->(@_);
    my $target=$targetPlan->(@_);
    if ($target) {
        $target->{preview}{remaining}+=$plan->{preview}{remaining} if $plan && MSwitch_Diag_OnceEligible($h->{NAME});
        $plan=$target;
    }
    return $plan unless ReadingsVal($h->{NAME},'.Trigger_log','off') eq 'on';
    my $v=$resources->($h);
    return $plan unless $canStop->($v);
    if ($plan) {++$plan->{preview}{remaining};return $plan}
    return {sig=>$sig,kind=>'storage',hex=>'off',listHash=>$diagHash->(ReadingsVal($h->{NAME},'.Device_Events','')),events=>$v->{events},bytes=>$v->{bytes},uuid=>$h->{FUUID}//'',
        preview=>{remaining=>1,field=>'storage',before=>'on',after=>'off',events=>$v->{events},bytes=>$v->{bytes}}};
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
    $run->{learnObserved}{$name}=1 if $run->{phase} eq 'observe';
    if ($run->{batch}) {
        $run->{batch}{$name}='warning' unless $run->{batch}{$name} eq 'error';
    } else {
        MSwitch_LOG($name,8,$warning);
    }
};

$api->{RuntimeError}=sub {
    # Vorher: neu. Erster und bis zu neun weitere Fehler je Device, keine Vollprotokolle.
    my ($name,$message)=@_;
    my $r=$MSwitch_Diag_OnceRun or return;
    return if $r->{batch} ? !exists($r->{batch}{$name}) : $r->{device} ne $name;
    $r->{learnObserved}{$name}=1 if $r->{phase} eq 'observe';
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

# Begrenzte persistente Diagnoseerfahrung. Keine Rohwerte, Namen, Befehle
# oder Ereignisprotokolle. Datei wird nur am Ende eines beobachteten Tests geaendert.
my $learnUpdate=sub {
    my ($observations)=@_;
    return {} unless keys %$observations;
    require JSON::PP;
    require File::Spec;
    require Fcntl;
    require IO::Handle;
    my $dir=File::Spec->catdir(AttrVal('global','modpath','.'),'log');
    my $file=File::Spec->catfile($dir,'MSwitch_Diag8_Learning.json');
    # Ein fester, privater Lock und genau eine temporaere Datei. Auch nach
    # einem Prozessabbruch koennen keine zufaellig benannten Dateien anwachsen.
    my $lockPath=$file.'.lock';
    sysopen(my $lock,$lockPath,Fcntl::O_RDWR()|Fcntl::O_CREAT()|Fcntl::O_NOFOLLOW()|Fcntl::O_NONBLOCK(),0600)
        or die 'Lernstatistik: Lockdatei nicht verfuegbar';
    my @lockStat=stat($lock);
    die 'Lernstatistik: ungueltige Lockdatei' unless -f $lock && @lockStat && $lockStat[4]==$> && $lockStat[3]==1;
    flock($lock,Fcntl::LOCK_EX()|Fcntl::LOCK_NB()) or die 'Lernstatistik: paralleler Schreibvorgang';
    my $tmp=$file.'.tmp';
    if (-e $tmp || -l $tmp) {
        my @st=lstat($tmp);
        die 'Lernstatistik: ungueltige temporaere Datei' unless @st && !-l _ && -f _ && $st[4]==$> && $st[3]==1;
        unlink($tmp) or die 'Lernstatistik: temporaere Datei nicht entfernbar';
    }
    my $maxBytes=262144;
    my $maxDevices=512;
    my $now=time;
    my $store={version=>1,devices=>{}};
    my $json=JSON::PP->new->utf8->canonical->max_depth(12);
    if (-e $file || -l $file) {
        sysopen(my $fh,$file,Fcntl::O_RDONLY()|Fcntl::O_NOFOLLOW()|Fcntl::O_NONBLOCK()) or die 'Lernstatistik nicht lesbar';
        my @st=stat($fh);
        die 'Lernstatistik: Dateityp, Besitzer oder Groesse unzulaessig' unless -f $fh && @st && $st[4]==$> && $st[3]==1 && $st[7]<=$maxBytes;
        binmode($fh);
        my $buf='';
        while (length($buf)<=$maxBytes) {
            my $n=read($fh,my $chunk,8192);
            die 'Lernstatistik nicht lesbar' unless defined $n;
            last if !$n;
            $buf.=$chunk;
        }
        close $fh or die 'Lernstatistik nicht lesbar';
        die 'Lernstatistik: Groessenlimit' if length($buf)>$maxBytes;
        my $old=$json->decode($buf);
        die 'Lernstatistik: ungueltiges Format' unless ref($old) eq 'HASH' && ($old->{version}//0)==1 && ref($old->{devices}) eq 'HASH';
        for my $key (keys %{$old->{devices}}) {
            my $e=$old->{devices}{$key};
            next unless $key =~ /\A[0-9a-f]{64}\z/ && ref($e) eq 'HASH' && ($e->{signature}//'') =~ /\A[0-9a-f]{64}\z/
              && ($e->{last}//'') =~ /\A[0-9]{1,12}\z/ && $e->{last}<=$now+86400 && $now-$e->{last}<=90*86400
              && ($e->{runs}//'') =~ /\A[0-9]{1,5}\z/ && $e->{runs}<=10000
              && ($e->{errorRuns}//'') =~ /\A[0-9]{1,5}\z/ && $e->{errorRuns}<=$e->{runs} && ref($e->{missing}) eq 'HASH';
            my %missing;
            for my $rd (qw(EVENT EVTFULL EVTPART1 EVTPART2 EVTPART3)) {
                my $c=$e->{missing}{$rd};
                $missing{$rd}=0+$c if defined($c) && !ref($c) && $c =~ /\A[0-9]{1,5}\z/ && $c<=$e->{runs};
            }
            $store->{devices}{$key}={signature=>$e->{signature},last=>0+$e->{last},runs=>0+$e->{runs},errorRuns=>0+$e->{errorRuns},missing=>\%missing};
        }
    }
    my %result;
    for my $name (sort keys %$observations) {
        my $o=$observations->{$name};
        my $key=$diagHash->($name);
        my $e=$store->{devices}{$key};
        if (!$e || $e->{signature} ne $o->{signature}) {
            $e=$store->{devices}{$key}={signature=>$o->{signature},runs=>0,errorRuns=>0,missing=>{}};
        }
        $e->{last}=$now;
        if ($e->{runs}<10000) {
            ++$e->{runs};
            ++$e->{errorRuns} if $o->{error};
            for my $rd (qw(EVENT EVTFULL EVTPART1 EVTPART2 EVTPART3)) {
                ++$e->{missing}{$rd} if $o->{missing}{$rd};
            }
        }
        my @lines=("LERNSTATISTIK | $e->{runs} beobachtete Tests seit gleicher Konfiguration, $e->{errorRuns} mit Laufzeitfehler.");
        for my $rd (sort keys %{$e->{missing}}) {
            push @lines,"HINWEIS | WIEDERKEHRENDES_READING | $rd fehlte in $e->{missing}{$rd} Tests; Eventformat bzw. Initialisierung pruefen." if $e->{missing}{$rd}>=2;
        }
        $result{$name}=\@lines;
    }
    my @keys=sort {$store->{devices}{$b}{last}<=>$store->{devices}{$a}{last} || $a cmp $b} keys %{$store->{devices}};
    if (@keys>$maxDevices) { delete $store->{devices}{$_} for @keys[$maxDevices..$#keys]; }
    my $payload=$json->encode($store);
    die 'Lernstatistik: Groessenlimit erreicht' if length($payload)>$maxBytes;
    sysopen(my $fh,$tmp,Fcntl::O_WRONLY()|Fcntl::O_CREAT()|Fcntl::O_EXCL()|Fcntl::O_NOFOLLOW(),0600)
        or die 'Lernstatistik: temporaere Datei nicht anlegbar';
    my $ok=eval {
        binmode($fh);
        print {$fh} $payload or die 'Lernstatistik: Schreiben fehlgeschlagen';
        $fh->flush or die 'Lernstatistik: Flush fehlgeschlagen';
        $fh->sync or die 'Lernstatistik: Sync fehlgeschlagen';
        close($fh) or die 'Lernstatistik: Schliessen fehlgeschlagen';
        rename($tmp,$file) or die 'Lernstatistik: atomarer Austausch fehlgeschlagen';
        1;
    };
    if (!$ok) { my $err=$@; close($fh) if defined(fileno($fh)); unlink($tmp); die $err; }
    return \%result;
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
            my ($snapshot,$attrs,$signature)=MSwitch_Diag_ConfigSnapshot($h);
            $r->{learnSig}{$n}=$diagHash->($signature);
            my %meta;
            my $base=$r->{startView}{$n}=$resources->($h);
            my ($summary)=MSwitch_Diag_ConfigScan($h,$snapshot,$attrs,undef,\%meta);
            die unless $summary =~ /FEHLER (\d+) \| WARNUNG (\d+)/;
            my ($errors,$warnings)=($1,$2);
            if ($errors || $warnings) {
                $meta{total}=$errors+$warnings;
                $meta{repairs}=0;
                if ($errors || $warnings || $canStop->($base)) {
                    # Count only. Never retain a plan, token or changed configuration.
                    my $plan=eval { MSwitch_Diag_RepairPlan($h,$snapshot,$attrs,$signature) };
                    if ($@) { delete $meta{repairs}; }
                    elsif ($plan) {
                        $meta{repairs}=$plan->{preview}{remaining};
                        $meta{limited}=1 if $plan->{preview}{limited};
                    }
                }
            }
            $r->{analysis}{$n}=\%meta if %meta;
            $errors ? 'error' : $warnings ? 'warning' : 'ok';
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
    my ($h,$batch,$seconds,$jumpOnce)=@_;
    my $name=$h->{NAME};
    return MSwitch_Diag_OnceStatus($name) if MSwitch_Diag_OnceLocked();
    return {device=>$name,status=>'error',error=>'MSwitch_Debug 2/3 und MSwitch_LogLevel 7 oder 6+7 erforderlich.'}
        unless $batch || $jumpOnce || MSwitch_Diag_OnceEligible($name);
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
    my $run={process=>$process->(),device=>$name,id=>$id,token=>[$id],started=>$now,until=>$now+$duration,duration=>$duration,
        jumpOnce=>$jumpOnce?1:0,level=>!$jumpOnce && MSwitch_Diag_Level($name) eq '6+7'?'6+8':'8',phase=>'setup',lines=>[],chars=>0,omitted=>0,blocked=>{},runtimeEntries=>0,fileErrors=>0};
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
            MSwitch_Diag_SafeScan($run) if defined &MSwitch_Diag_SafeScan;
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
        $run->{startView}{$name}=$resources->($h);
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
        MSwitch_Diag_SafeScan($r) if defined &MSwitch_Diag_SafeScan;
        if (!$r->{abort} && !$r->{manual} && !$r->{captureFailed}) {
            my $learnOk=eval {
                my %obs;
                for my $n (keys %{$r->{learnObserved}||{}}) {
                    next unless $r->{learnSig}{$n} && $defs{$n} && ($r->{batch}{$n}//'') =~ /\A(?:ok|warning|error)\z/;
                    my (undef,undef,$signature)=MSwitch_Diag_ConfigSnapshot($defs{$n});
                    next unless $diagHash->($signature) eq $r->{learnSig}{$n};
                    $obs{$n}={signature=>$r->{learnSig}{$n},error=>!!$r->{firstRuntimeError}{$n},missing=>$r->{missingEvent}{$n}||{}};
                }
                my $result=$learnUpdate->(\%obs);
                for my $n (keys %$result) {
                    push @{$r->{analysis}{$n}{notes}},@{$result->{$n}};
                }
                1;
            };
            if (!$learnOk) { for my $n (keys %{$r->{learnObserved}||{}}) {
                push @{$r->{analysis}{$n}{notes}},'WARNUNG | LERNSTATISTIK | Speicherung fehlgeschlagen; vorhandene Datei blieb soweit moeglich erhalten.';
            } }
        }
        # Ein zweiter Messpunkt am Ende, ohne periodisches Polling.
        eval {
            my ($dup)=MSwitch_ResourceTimers(\@intAtA);
            for my $n (keys %{$r->{startView}//{}}) {
                next unless $defs{$n} && ($defs{$n}{TYPE}//'') eq 'MSwitch';
                my $v=$resources->($defs{$n},$dup);
                my $base=$r->{startView}{$n};
                my @issues=$resourceIssues->($v,$base);
                next unless @issues || $base->{large} || $base->{duplicates} || $base->{history};
                my $meta=$r->{analysis}{$n}//={};
                my @existing=grep {$_->{code}!~/^(?:EVENTLISTE_GROSS|TIMER_MEHRFACH|HISTORIE_LIMIT|DEBUG_LOGGROESSE)$/} @{$meta->{issues}//[]};
                my @now=map {+{severity=>'WARNUNG',code=>$_->[0],where=>$_->[1],cause=>$_->[2],tip=>$_->[3]}} @issues;
                $meta->{issues}=[@existing,@now];
                my @previous=$resourceIssues->($base);
                $meta->{total}=($meta->{total}//0)-scalar(@previous)+scalar(@now);
                $meta->{total}=scalar(@existing)+scalar(@now) if $meta->{total}<@existing+@now;
                if (!@now && !$meta->{total} && ($r->{batch}{$n}//'') eq 'warning' && !$r->{missingEvent}{$n}) {
                    $r->{batch}{$n}='ok';
                }
                push @{$meta->{notes}},$resourceText->($v,$base);
                $r->{batch}{$n}='warning' if @now && ($r->{batch}{$n}//'') eq 'ok';
                if (!$r->{abort} && !$r->{manual}) {
                    if (defined $meta->{repairs} || !defined $meta->{limited} && !@existing) {
                        my $count=($meta->{repairs}//0)+($canStop->($v)?1:0)-($canStop->($base)?1:0);
                        $meta->{repairs}=$count>0?$count:0;
                    }
                } else {delete $meta->{repairs}}
            }
            1;
        } or $r->{abort}//='Ressourcenvergleich unvollstaendig';
        $main::MSwitch_Diag_BatchLast={process=>$processText->($r),status=>$r->{abort}?'aborted':'done',rows=>$r->{batch},safeHits=>$r->{safeHits}||{},analysis=>$r->{analysis},firstRuntimeError=>$r->{firstRuntimeError}};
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
            my ($currentR,$currentA,$s)=MSwitch_Diag_ConfigSnapshot($h);
            if (!defined($r->{signature}) || $s ne $r->{signature}) {
                MSwitch_LOG($name,8,'WARNUNG | Konfiguration waehrend Diagnose geaendert (z.B. native Schutzfunktion oder FHEM-Kern); Ergebnis eingeschraenkt.');
                MSwitch_Diag_ConfigMaybe($name,undef,1,'Einmaldiagnose Ende');
            }
            if (!$r->{abort} && !$r->{manual} && !$r->{captureFailed} && ($r->{learnObserved}{$name} || $r->{firstRuntimeError}{$name} || $r->{missingEvent}{$name})
                    && defined($r->{signature}) && $s eq $r->{signature}) {
                my $learnOk=eval {
                    my $result=$learnUpdate->({$name=>{signature=>$diagHash->($s),error=>!!$r->{firstRuntimeError}{$name},missing=>$r->{missingEvent}{$name}||{}}});
                    $end.="\n\n  ".join("\n  ",@{$result->{$name}||[]});
                    1;
                };
                $end.="\n  WARNUNG | LERNSTATISTIK | Speicherung fehlgeschlagen; bisherige Statistik nicht ersetzt." unless $learnOk;
            }
            if (!$r->{abort} && !$r->{manual} && defined($r->{signature}) && $s eq $r->{signature}) {
                my $learnOk=eval {
                    my $messages=$ruleObserve->($h,$currentR,$currentA,$s);
                    if (@$messages) {
                        $end.="\n  ".join("\n  ",@$messages);
                        # Neue Freigabe erst nach beobachteter Aenderung. Nie hier speichern.
                        if (grep {/Vorschlaege freigegeben/} @$messages) {
                            my $candidate=MSwitch_Diag_RepairPlan($h,$currentR,$currentA,$s);
                            if ($candidate) {
                                $r->{candidate}=$candidate;
                                $end.="\n  Nach Lernen erneut geprueft: $candidate->{preview}{remaining} bestaetigungspflichtige Vorschlaege.";
                            }
                        }
                    }
                    1;
                };
                $end.="\n  WARNUNG | LERNREGELN | Regelspeicher nicht verfuegbar; feste Diagnose bleibt aktiv." unless $learnOk;
            }
            if (my $base=$r->{startView}{$name}) {
                my $v=$resources->($h);
                $end.="\n\nRESSOURCEN | ".$resourceText->($v,$base)."\n".$processText->($r);
                my %initial=map {$_->[0]=>1} $resourceIssues->($base);
                for my $item ($resourceIssues->($v,$base)) {
                    next if $initial{$item->[0]};
                    $end.="\nWARNUNG | $item->[0] | $item->[2]\n  Vorschlag: $item->[3]";
                }
                if (!$r->{abort} && defined($r->{signature}) && $s eq $r->{signature} && ($base->{large} || $v->{large})) {
                    $r->{candidate}=MSwitch_Diag_RepairPlan($h,$currentR,$currentA,$s);
                    $r->{footer}=~s/\nKorrekturvorschläge: [^\n]+// if defined $r->{footer};
                    $r->{footer}.="\nKorrekturen nach Bestaetigung: ".($r->{candidate}?$r->{candidate}{preview}{remaining}:0);
                }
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
    $MSwitch_Diag_OnceLast={jumpOnce=>$r->{jumpOnce},device=>$name,status=>$r->{abort}?'aborted':'done',runId=>$r->{id},duration=>$r->{duration},elapsed=>$elapsed,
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
        if ($meta && ($sev eq 'FEHLER' || $sev eq 'WARNUNG')) {
            my $list=$meta->{issues}//=[];
            my $slot=@$list;
            if ($slot>=10) {
                return unless $sev eq 'FEHLER';
                ($slot)=grep {$list->[$_]{severity} eq 'WARNUNG'} reverse 0..$#$list;
                return unless defined $slot;
            }
            my $short=sub {
                my $v=shift // '';
                return length($v)>380 ? substr($v,0,377).'...' : $v;
            };
            $list->[$slot]={severity=>$sev,code=>$code,where=>$short->($where),
                cause=>$short->($msg),value=>defined($value)?$short->(MSwitch_Condition_LogValue($value)):'',
                tip=>$short->($tip || ($code eq 'DEVICE_FEHLT' ?
                  'Geraetename und Verweis mit der aktuellen Geraeteliste abgleichen.' :
                  'Betroffenes Feld im Einzeltest pruefen. Keine eindeutige Korrektur ableitbar.'))};
        }
        if ($tip && ref($tips) eq 'ARRAY' && @$tips<20) {
            my $entry="$where | $code | $tip";
            $entry =~ s/([\x00-\x1f\x7f])/sprintf("\\x%02X",ord($1))/ge;
            push @$tips,$entry;
        }
    };
    if (defined $name && exists $defs{$name} && $defs{$name}==$h) {
        for my $issue ($resourceIssues->($resources->($h))) {
            my ($code,$where,$msg,$tip)=@$issue;
            $add->('WARNUNG',$code,$where,$msg,undef,$tip);
        }
    }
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
            # Nur eindeutig erkannte native Zeitfenster; 24 wird nativ zu 00.
            while ($text =~ /\[!?(\d{1,2}):(\d{1,2})-(\d{1,2}):(\d{1,2})(?:(?:\||\(DAYS\))[^\]]*)?\]/g) {
                my ($h1,$m1,$h2,$m2)=($1,$2,$3,$4);
                $add->('FEHLER','BEDINGUNG_ZEITFENSTER',$where,'Ungueltige Uhrzeit im Bedingungsfenster',$text,
                    'Beide Uhrzeiten im Format HH:MM kontrollieren.') if $h1>24 || $h2>24 || $m1>59 || $m2>59;
            }
            # Same simple bracket-count test as native condition evaluator, never evaluate.
            my $p=($text =~ tr/(//)-($text =~ tr/)//);
            my $b=($text =~ tr/[//)-($text =~ tr/]//);
            if (!$p && !$b && $text !~ /["'\\{}]/ && $text =~ /\A[\w\s.:\[\]()<>!=&|+-]+\z/) {
                my @stack;
                while ($text =~ /([()\[\]])/g) {
                    my $c=$1;
                    if ($c eq '(' || $c eq '[') { push @stack,$c; next; }
                    if (!@stack || pop(@stack) ne ($c eq ')' ? '(' : '[')) {
                        $add->('FEHLER','BEDINGUNG_KLAMMERFOLGE',$where,'Klammern gleich zahlreich, aber falsch verschachtelt',$text,
                            'Schliessende Klammer dem passenden Typ und der richtigen Gruppe zuordnen.');
                        last;
                    }
                }
            }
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
    my @timerIds;
    for my $i (1..5) {
        my $time=$r->{".Trigger_time_$i"}//'';
        $expr->($time,".Trigger_time_$i",0,0);
        $time =~ s/#\[dp\]/:/g;
        my $idx=0;
        for my $spec (split /\[NEXTTIMER\]/,$time) {
            my $loc=".Trigger_time_$i Timer ".++$idx;
            next unless length $spec;
            # Snippets, Perl and reading substitutions may generate whole timer fields.
            if ($spec =~ /[{}\[\]\$]/) {
                $add->('HINWEIS','TIMER_DYNAMISCH',$loc,'Zeitvorgabe wird erst nativ aufgeloest; Format und Intervall dann pruefen');
                next;
            }
            my (%field,%mode);
            my %known=map { $_=>1 } qw(TIME RANDOM REPEAT WDAY YEAR CW DATE CDAY CMONTH ID WEEK WEEKEND MDAY ARG);
            for my $part (split /\|/,$spec) {
                next if $part eq '';  # native editor uses empty separators
                my ($key,$val)=split /=/,$part,2;
                if (!defined($val) || !$known{$key}) {
                    $add->('WARNUNG','TIMER_FELD',$loc,"Unbekanntes oder unvollstaendiges Timerfeld: $key",undef,
                        'Timer im Editor neu pruefen; nur native Schluessel verwenden.');
                    next;
                }
                $add->('WARNUNG','TIMER_FELD_DOPPELT',$loc,"$key mehrfach gesetzt; letzter Wert gewinnt",undef,
                    'Die beabsichtigte Zeit oder Filterangabe einmal eintragen.') if exists $field{$key};
                $add->('WARNUNG','TIMER_TRENNZEICHEN',$loc,"$key enthaelt weiteres Gleichheitszeichen; nativer Parser liest nur bis dorthin",undef,
                    'Inhalt und Trennzeichen im Timereditor kontrollieren.') if $val =~ /=/;
                $field{$key}=$val;
            }
            %mode=map { $_=>$field{$_} } grep { defined($field{$_}) && length($field{$_}) } qw(TIME RANDOM REPEAT);
            my $clock=qr/(?:[01][0-9]|2[0-3]):[0-5][0-9]/;
            if (keys(%mode)>1) {
                # Advice only. Splitting changes the number of executions.
                my @modes=grep { exists $mode{$_} } qw(TIME RANDOM REPEAT);
                my @common=grep { length && !/^(?:TIME|RANDOM|REPEAT)=/ } split /\|/,$spec;
                my $days=grep { /^DAYS=/ } @common;
                my $note='';
                if ($days) {
                    $note=' DAYS ungueltig: Wochentage im Editor pruefen.';
                    if ($days==1 && !exists($field{WDAY}) && grep { /\ADAYS=[1-7](?:,[1-7])*\z/ } @common) {
                        s/^DAYS=/WDAY=/ for @common;
                        $note=' Falls Wochentage gemeint sind: WDAY statt DAYS.';
                    }
                }
                my $tip='Auf '.scalar(@modes).' getrennte Timer aufteilen. Jeder loest unabhaengig aus, mehrere Ausfuehrungen pro Tag moeglich.'.$note;
                my $i=0;
                my $examples=join(' ',map { 'Timer '.(++$i).': '.join('|',"$_=$mode{$_}",@common) } @modes);
                $tip.=' '.(length($tip)+length($examples)<380 ? $examples :
                    join(', ',@modes).' einzeln anlegen und gemeinsame Filter uebernehmen.');
                $add->('FEHLER','TIMER_KONFLIKT',$loc,join(' und ',@modes).' im selben Timer; dieser wird uebersprungen',$spec,$tip);
            } elsif (!keys %mode) {
                $add->('WARNUNG','TIMER_OHNE_ZEIT',$loc,'Keine aktive TIME-, RANDOM- oder REPEAT-Angabe',$spec,
                    'Zeitvorgabe im Timereditor ergaenzen oder ungenutzten Timer entfernen.');
            }
            if (exists $mode{TIME} && $mode{TIME} !~ /\A(?:$clock|[0-9]:[0-5][0-9]|$clock:[0-5][0-9])\z/) {
                $add->('FEHLER','TIMER_UHRZEIT',$loc,'Feste Uhrzeit nicht im nativen Format oder ausserhalb des Tages',$mode{TIME},
                    'HH:MM verwenden; Stunden 00 bis 23, Minuten 00 bis 59.');
            }
            if (exists $mode{RANDOM} && $mode{RANDOM} !~ /\A$clock-$clock\z/) {
                $add->('FEHLER','TIMER_RANDOM_FORMAT',$loc,'Zufallszeitfenster nicht im Format HH:MM-HH:MM',$mode{RANDOM},
                    'Beide Uhrzeiten mit gueltigen Stunden und Minuten eintragen.');
            }
            if (exists $mode{REPEAT}) {
                my $v=$mode{REPEAT};
                if ($v !~ /\A([0-9]{2}):([0-5][0-9])\*($clock)-($clock)\z/) {
                    $add->('FEHLER','TIMER_REPEAT_FORMAT',$loc,'Wiederholung nicht im Format HH:MM*HH:MM-HH:MM',$v,
                        'Positiven Wiederholungsabstand und beide Uhrzeiten zweistellig eintragen.');
                } else {
                    my ($hh,$mm,$from,$to)=($1,$2,$3,$4);
                    if ($hh==0 && $mm==0) {
                        $add->('FEHLER','TIMER_REPEAT_NULL',$loc,'Nullintervall: nativer Timer kann bei aufsteigendem Fenster endlos laufen',$v,
                            'Kein 00:00-Intervall verwenden. Gewuenschten positiven Abstand bewusst festlegen.');
                    }
                    if ($from ge $to) {
                        $add->('WARNUNG','TIMER_REPEAT_FENSTER',$loc,'Wiederholungsfenster leer oder umgekehrt; nativer Parser plant keine Wiederholung',$v,
                            'Start vor Ende setzen; Zeitfenster ueber Mitternacht in getrennte Timer aufteilen.');
                    }
                }
            }
            for my $key (qw(WDAY CMONTH CDAY WEEK WEEKEND)) {
                my $v=$field{$key}//'';
                next unless length $v;
                my $max={WDAY=>7,CMONTH=>12,CDAY=>31,WEEK=>53,WEEKEND=>1}->{$key};
                my @parts=split /,/,$v,-1;
                my $bad=($key eq 'WEEKEND' && $v !~ /\A[01]\z/);
                for my $p (@parts) {
                    next if $key eq 'CDAY' && $p =~ /\A(?:odd|even|lastday)\z/;
                    next if $key eq 'WEEK' && $p =~ /\A(?:odd|even)\z/;
                    $bad=1 unless $p =~ /\A[0-9]{1,2}\z/ && $p>=($key eq 'WEEKEND'?0:1) && $p<=$max;
                }
                $add->('WARNUNG','TIMER_FILTER',$loc,"Ungueltige Werte fuer $key",$v,
                    'Auswahl im Timereditor pruefen; Filter koennen sonst alle Ausfuehrungen verhindern.') if $bad;
            }
            if (length($field{ID}//'')) {
                if ($field{ID} !~ /\A[0-9]+\z/) {
                    $add->('WARNUNG','TIMER_ID_FORMAT',$loc,'Timer-ID ist keine nichtnegative ganze Zahl',$field{ID},
                        'ID im Timereditor kontrollieren.');
                } elsif ($i>=3 && $field{ID} ne '0') {
                    push @timerIds,[$loc,$field{ID}];
                }
            }
            for my $key (qw(YEAR CW MDAY)) {
                $add->('WARNUNG','TIMER_FILTER_INAKTIV',$loc,"$key wird im derzeitigen Timerparser nicht als Filter ausgewertet",undef,
                    'Gewuenschte Begrenzung mit einem unterstuetzten Timerfilter oder einer Bedingung abbilden.') if length($field{$key}//'');
            }
            if (length($field{DATE}//'')) {
                for my $date (split /,/,$field{DATE},-1) {
                    my ($d,$m,$y)=split /\./,$date,-1;
                    if ($date !~ /\A(?:[0-9]{1,2}|\*)\.(?:[0-9]{1,2}|\*)\.(?:[0-9]{4}|\*)\z/
                        || ($d ne '*' && ($d<1 || $d>31)) || ($m ne '*' && ($m<1 || $m>12))) {
                        $add->('WARNUNG','TIMER_DATUM',$loc,'Datumsfilter ungueltig',$date,
                            'Tag.Monat.Jahr verwenden; * steht fuer eine beliebige Komponente.');
                    }
                }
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
    my %ids;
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
        if (defined($f[14]) && $f[14] ne '') {
            if ($f[14] =~ /\A[0-9]+\z/) { $ids{$f[14]}=1; }
            else {
                $add->('WARNUNG','ZWEIG_ID_FORMAT',$where,'Zweig-ID ist keine nichtnegative ganze Zahl',$f[14],
                    'ID im Befehlszweigeditor pruefen; keine ID automatisch ersetzen.');
            }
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
            if ($mode =~ /\Adelay[012]\z/ && $delay !~ /[\[\{\$]/ && $delay ne '') {
                if ($delay =~ /\A-\d+\z/) {
                    $add->('WARNUNG','DELAY_NEGATIV',$ctx,'Negativer Delay liegt in der Vergangenheit',$delay,
                        'Nichtnegative Verzogerungsdauer bewusst eintragen.');
                } elsif ($delay =~ /\A\d+\.\d+\z/ || $delay =~ /\A(?:\d|\d{3,}):\d\d:\d\d\z/) {
                    $add->('FEHLER','DELAY_FORMAT',$ctx,'Nativer Delayparser akzeptiert ganze Sekunden oder genau HH:MM:SS',$delay,
                        'Zeitangabe in ganze Sekunden oder zweistelliges HH:MM:SS umwandeln; Rundung bewusst waehlen.');
                }
            }

            if ($mode =~ /\Aat/ && $delay ne '' && $delay ne '0' && $delay !~ /[\[\{\$]/ && $delay !~ /\A(?:[01][0-9]|2[0-3]):[0-5][0-9]:[0-5][0-9]\z/) {
                $add->('FEHLER','AT_FORMAT',$ctx,'Feste Ausfuehrungszeit erfordert HH:MM:SS',$delay,
                    'Gueltige feste Uhrzeit zweistellig in HH:MM:SS eintragen; nicht mit einer Sekunden-Dauer verwechseln.');
            }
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
        if ($repeats =~ /\A\d+\z/ && $repeats>0 && $interval ne '' && $interval ne 'undefined' && $interval !~ /[\[\{\$]/ && $interval !~ /\A\d+(?:\.\d+)?\z/) {
            $add->('WARNUNG','REPEAT_ABSTAND_FORMAT',$where,'Aktionswiederholung erwartet Sekunden als Zahl',$interval,
                'Abstand in Sekunden umrechnen, sofern die urspruengliche Dauer eindeutig ist.');
        }
        $expr->($interval,"$where Wiederholungsabstand",0,0) if $interval =~ /[\[\{\$]/;
        $add->('WARNUNG','ZWEIG_NICHT_GELISTET',$where,'Detailzweig fehlt in .Device_Affected') unless exists $listed{$branch};
    }
    for my $branch (sort keys %listed) {
        $add->('WARNUNG','ZWEIGDETAIL_FEHLT','.Device_Affected',"Keine Detailzeile fuer $branch") unless exists $rows{$branch};
    }
    for my $pair (@timerIds) {
        $add->('WARNUNG','TIMER_ID_FEHLT',$pair->[0],"Keine gespeicherte Zweig-ID $pair->[1] gefunden",undef,
            'Ziel-ID und Befehlszweige kontrollieren. Keine ID automatisch ersetzen.') unless exists $ids{$pair->[1]};
    }
    # Der native Distributor liest je Zeile Event=>cmd1 ID <Nummer>.
    # Die eigentliche Event-Regel bleibt eine Regex; hier niemals kompilieren.
    my %routes;
    for my $line (split /\r?\n/,($r->{'.Distributor'}//'')) {
        next if $line eq '' || $line eq 'undef';
        my ($event,$destination)=split /=>/,$line,2;
        if (!defined($destination) || $event eq '' || $destination !~ /\Acmd[12] +ID +([0-9]+)(?: +.*)?\z/) {
            $add->('WARNUNG','DISTRIBUTOR_FORMAT','.Distributor','Unvollstaendige Zuordnung; erwartet Event=>cmd1 oder cmd2, ID, Nummer',undef,
                'Eventverteiler im Editor erneut pruefen und Zielzweig auswaehlen.');
            next;
        }
        my $id=$1;
        $add->('WARNUNG','DISTRIBUTOR_DOPPELT','.Distributor','Eventregel mehrfach definiert; letzte Zuordnung gewinnt',undef,
            'Mehrfachdefinitionen im Eventverteiler vergleichen.') if $routes{$event}++;
        $add->('WARNUNG','DISTRIBUTOR_ID_FEHLT','.Distributor',"Keine gespeicherte Zweig-ID $id gefunden",undef,
            'Ziel-ID und Befehlszweige vergleichen; keine andere ID automatisch zuordnen.') if $id ne '0' && !exists $ids{$id};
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
            $msg.=' Direktes Befehlsziel: Kompatible Geräte prüfen oder nur den betroffenen Zweig löschen.' if grep {/^Zweig /} keys %{$missing{$dev}};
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
        if ($ok && $run->{phase} eq 'setup' && ($summary =~ /(?:FEHLER|WARNUNG) [1-9]/ || $canStop->($resources->($h)))) {
            $run->{candidate}=eval { MSwitch_Diag_RepairPlan($h,MSwitch_Diag_ConfigSnapshot($h)) };
            if ($run->{candidate}) {
                $run->{footer}.="\nKorrekturvorschläge: ".$run->{candidate}{preview}{remaining}.". Jede Aenderung einzeln pruefen und bestaetigen.";
                $run->{footer}.=" Weitere Kandidaten werden nach dem naechsten Schritt geprueft (Arbeitslimit)." if $run->{candidate}{preview}{limited};
                if (($run->{candidate}{preview}{source}//'') eq 'learned') {
                    my $p=$run->{candidate}{preview};
                    $run->{footer}.="\nErlernte Regel: $p->{rule} | $p->{evidence} verifizierte Beispiele. Vorschau und Bestaetigung erforderlich.";
                }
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
        if ($MSwitch_Diag_OnceRun->{phase} eq 'observe' &&
                $routine =~ /\A(?:MSwitch_Notify_Dispatch|MSwitch_Execute_Timer|MSwitch_Delay_Execute|MSwitch_Repeat_Execute|MSwitch_Set)\z/ &&
                (!$MSwitch_Diag_OnceRun->{batch} || exists $MSwitch_Diag_OnceRun->{batch}{$name})) {
            # Ein Bit pro beobachtetem Device, auch bei Millionen Events.
            $MSwitch_Diag_OnceRun->{learnObserved}{$name}=1;
        }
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
