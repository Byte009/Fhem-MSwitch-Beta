# MSwitch Level 8. Nur beim ersten Bedarf je Modulstand geladen.
package main;
use strict;
use warnings;
our (%defs,%attr,%data,$MSwitch_Diag_OnceRun,$MSwitch_Diag_OnceLast,$MSwitch_Diag_OnceSerial);
my ($vupdate)=MSwitch_Test_ModuleDefaults();
my $MSwitch_Diag_OnceLimit=524288;
our ($MSwitch_Diag_Repair,$MSwitch_Diag_Cause);
my $api={version=>2};
# Dauerhafte Regelnummern. Nur anhaengen, entfernte Positionen als _ reservieren.
my @catalog=qw(
 argument command condition delay reading reference storage target timer
 cmp_decimal_point cmp_literal_mixed cmp_literal_num cmp_literal_text cmp_num cmp_number_quotes cmp_order_sign cmp_quoted_num cmp_smart_quotes cmp_split_sign cmp_state_case cmp_state_close cmp_state_op cmp_state_open cmp_state_quotes cmp_state_sql cmp_strict_sign cmp_text cmp_time_window cmp_unit_text cmp_unquoted_text cmp_window_brackets
 clock_pad clock_short clock_space
 dur_colon dur_fraction dur_h dur_min dur_mixed dur_ms dur_pad dur_plus dur_s dur_space
 rep_count rep_decimal rep_space rep_time rep_unit
 delay_comma delay_pad_hour delay_pad_minute delay_pad_second delay_seconds_long_hour delay_seconds_short_hour delay_trim
 cmp_or_text cmp_and_text cmp_or_num cmp_and_num cmp_range_rhs cmp_empty cmp_sort_num cmp_state_list cmp_state_pair cmp_range_chain
 evt_quote evt_text evt_wrap evt_decimal evt_number evt_regex_op evt_regex_text clock_join clock_logic perl_read_name evt_alternative evt_range evt_num_list clock_read_join
 mix_precedence day_outside day_csv day_word state_tail state_head time_equal time_disjoint time_subset days_disjoint self_order self_equal self_unequal text_as_number regex_star regex_partial event_value event_missing reading_default doif_quoted
 invalid_numeric_suffix cmd_unreached
);
my %ruleNo=map {$catalog[$_]=>sprintf('R%03d',$_+1)} grep {$catalog[$_] ne '_'} 0..$#catalog;
my $assignNumbers=sub {
 my $db=shift; my $all=$db->{patterns}||{};my %used;
 my $last=$db->{lastRuleNumber}//100000;
 die 'rule counter' unless $last=~/^\d{6,10}$/ && $last>=100000;
 for my $e(values %$all){
  next unless defined $e->{localNumber};
  my $v=$e->{localNumber};die 'rule number' unless $v=~/^\d{6,10}$/ && $v>100000 && !$used{$v}++;
  $last=$v if $v>$last;
 }
 for my $id(sort keys %$all){$all->{$id}{localNumber}//=++$last}
 $db->{lastRuleNumber}=$last;
};
my $numberFor=sub {
 my ($k,$db,$code)=@_;$k//='';$code//='';
 return $ruleNo{$k} if exists $ruleNo{$k};
 my $local=(($db->{patterns}||{})->{$k}||{})->{localNumber};
 return "R$local" if $local;
 return 'R009' if $code=~/^(?:TIMER_|ZEIT)/;
 return 'R007' if $code=~/^(?:EVENTLISTE_|CONFIG_IMPORT)/;
 return 'R008' if $code=~/^(?:DEVICE_|GRUPPE_|ZWEIG_)/ || $k eq 'group';
 return 'R001' if $code=~/^ARGUMENT_/;
 return 'R002' if $code=~/^COMMAND_/;
 return 'R005' if $code=~/^READING_/;
 return 'R004' if $code=~/^(?:DELAY_|AT_|REPEAT_)/;
 return 'R003' if $code=~/^(?:BEDINGUNG_|VERGLEICH_|MSW_INPUT_|TESTREGEL_|PERL_)/;
 return 'R006' if $k eq 'guided'||$code=~/^(?:SNIPPET_|DISTRIBUTOR_|REFERENCE_)/;
 return '';
};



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
    return 1 if $cmd =~ /\A(?:diag8\w*|del_function_data|del_history_data|testRun|testFailed|testStop|testList|configAttr\w+|generator\w+|extractbackup\w*|deletefiles|createconf|wizard\w*|showgroup|undo|savetemplate|loadreadings|template|groupreload|notifyset|fullrestore\w*|uploadlocal|getbackup\w*|fullbackup|getdevices|getraw|whitelist|loadnotify|reload_Assoziations|loadat|clearlog|setbridge|logging|reset_device|Writesequenz|VUpdate|deletesinglelog|sort_device|set_trigger\w*|trigger|devices|details\w*|change_renamed|search_free|addevent|backup_MSwitch|saveconfig|savesys|delcmds|add_device|del_device|del_trigger|Dynsetlist\w*)\z/;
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
# Nur innerhalb eines synchronen Batch-Schrittes, keine Livewerte über Timergrenzen.
our ($mswBatchStepCache,$mswScanCache);
my $resources=sub {
    my ($h,$dup)=@_;
    my $n=$h->{NAME};
    if (!defined($dup) && $mswScanCache && $mswScanCache->{name} eq $n) {
        return $mswScanCache->{base} if $mswScanCache->{base};
        ($mswBatchStepCache->{timers})=MSwitch_ResourceTimers(\@intAtA) unless $mswBatchStepCache->{timers};
        $dup=$mswBatchStepCache->{timers};
    }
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
# Neu: Schalter gilt für Einzel- und Gesamtdiagnose; ohne explizites on deaktiviert.
our $mswIsolatedLearningTest;
my $learningOn=sub {
    return 1 if $mswIsolatedLearningTest;
    return 0 if $main::MSwitch_Blocked{learning}; # MSW_RELEASE_TEMP
    return main::MSwitch_C2Learning("mode",'off') eq 'on';
};
my ($feedback,$study,$selectPlan,$learnedTarget);
our ($mswCheckAll,$mswRepairStore);
my $targetPlan=sub {
    my ($h,$r,$a,$sig,$wanted,$list)=@_;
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
        push @$list,{field=>'target',branch=>$f[0],id=>$f[14],before=>$old} if $list;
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
# Gruppenkorrektur nur für eindeutige statische Mitglieder.
my $groupPlans=sub {
    my ($h,$r,$a,$rows,$list)=@_;
    my $value=$a->{MSwitch_Device_Groups}//'';
    return unless length $value;
    my (%groups,@lines);
    for my $line(split /\n/,$value,-1){
        next if $line eq '';
        return unless $line=~/\A([A-Za-z0-9_.-]+)->(.+)\z/ && !exists $groups{$1};
        $groups{$1}=$2;
    }
    for my $g(sort keys %groups){
        next unless $groups{$g}=~/\A[A-Za-z0-9_.-]+(?:,[A-Za-z0-9_.-]+)*\z/;
        my @members=split /,/,$groups{$g};
        my %seen;
        next if grep {$seen{$_}++ || $_ eq $g || /^(?:MSwitch_Self|FreeCmd|no_device|undefined)$/} @members;
        my @missing=grep {!exists($defs{$_}) && !exists($groups{$_})} @members;
        next unless @missing;
        my %parents=($g=>1);
        for(1..scalar keys %groups){
            my $count=keys %parents;
            for my $key(keys %groups){
                $parents{$key}=1 if grep {$parents{$_}} split /,/,$groups{$key};
            }
            last if keys(%parents)==$count;
        }
        my @commands;
        for my $row(@$rows){
            my @f=split /#\[NF\]/,$row,-1;
            next unless @f>=19 && $f[0]=~/^(.+)-AbsCmd\d+$/ && $parents{$1};
            push @commands,[@f[0..4]] if grep {length && $_ ne 'no_action'} @f[1,2];
        }
        my $refs=join("\n",@$rows,values %$r);
        next unless @commands || keys(%parents)>1 || $refs=~/(?<![\w.-])\Q$g\E(?:-AbsCmd\d+)?(?![\w.-])/;
        for my $old(@missing){
            push @$list,{field=>'group',branch=>$g,code=>'DEVICE_FEHLT',before=>"$g->$groups{$g}",member=>$old,
                missing=>\@missing,members=>\@members,commands=>\@commands,groups=>[sort keys %groups]};
        }
    }
};
my $groupAction=sub {
    my ($h,$r,$p,$op,$id)=@_;
    my $n=$h->{NAME};my $v=$p->{preview};my $g=$v->{branch};my $old=$v->{member};
    return unless ($h->{FUUID}//'') eq $p->{uuid} && !exists $defs{$old};
    my %missing=map {$_=>1} @{$v->{missing}};
    my %present=map {$_=>1} @{$v->{members}};
    my %groups=map {$_=>1} @{$v->{groups}};
    my $valid=sub {
        my ($d)=@_;
        return unless defined $d && !$present{$d} && @{$v->{commands}};
        for my $f(@{$v->{commands}}){
            return unless $compatible->({old=>$old,groups=>\%groups,fields=>$f},$d,$n);
        }
        return 1;
    };
    if($op eq 'options'){
        my @options;
        for my $d(sort keys %defs){
            next unless $valid->($d);
            push @options,{name=>$d,alias=>AttrVal($d,'alias',''),type=>$defs{$d}{TYPE}};
        }
        $p->{offered}={map {$_->{name}=>($defs{$_->{name}}{FUUID}//'')} @options};
        return {device=>$n,status=>'options',choices=>\@options,fields=>['','','','','']};
    }
    return unless $p->{offered} && $op=~/\A(?:remove|purge|replace)\z/;
    if($op eq 'replace'){
        return unless $valid->($id) && exists $p->{offered}{$id} && $p->{offered}{$id} eq ($defs{$id}{FUUID}//'');
    }else{return if defined $id}
    my @new;
    for(@{$v->{members}}){
        next if $op eq 'purge' && $missing{$_};
        next if $op eq 'remove' && $_ eq $old;
        push @new,($_ eq $old?$id:$_);
    }
    return unless @new;
    my $value=AttrVal($n,'MSwitch_Device_Groups','');
    my $after=$g.'->'.join(',',@new);
    my $before=$v->{before};
    return unless $value=~s/^\Q$before\E$/$after/m;
    my (undef,$attrs,$sig)=MSwitch_Diag_ConfigSnapshot($h);
    return unless $sig eq $p->{sig} && !grep {exists $defs{$_}} keys %missing;
    my %test=(%$attrs,MSwitch_Device_Groups=>$value);
    my ($summary)=MSwitch_Diag_ConfigScan($h,$r,\%test);
    return unless defined $summary;
    require File::Path;require File::Spec;require File::Temp;
    my $dir=File::Spec->catdir(AttrVal('global','backupdir','restoreDir'),'MSwitch','Level8');
    File::Path::make_path($dir,{mode=>0700}) unless -d $dir;
    my $copy=MSwitch_Backup_SaveDevice($h,'rename');
    return unless $copy && index(MSwitch_Asc($copy),'#A MSwitch_Device_Groups -> ')>=0;
    $p->{backup}=MSwitch_Backup_Version($dir,$n,$copy) or return;
    $v->{after}=$after;$p->{hex}=$value;$p->{reading}=join(',',@new);
    return 1;
};

my $targetAction=sub {
    return $groupAction->(@_) if ($_[2]{kind}//"") eq "group";
    my ($h,$r,$p,$op,$id)=@_;
    my $n=$h->{NAME};my $v=$p->{preview};my $old=$p->{old};my $branch=$v->{branch};
    return unless ($h->{FUUID}//'') eq $p->{uuid} && !exists($defs{$old});
    my @fields=@{$p->{fields}};
    my @list=split /,/,$r->{'.Device_Affected'},-1;
    my @rows=split /#\[ND\]/,MSwitch_Asc($r->{'.Device_Affected_Details_new'}),-1;
    my %taken=map {$_=>1} @list;
    for(@rows){my ($k)=split /#\[NF\]/; $taken{$k}=1 if defined $k}
    my $branchFor=sub {
        my ($id)=@_;
        my $slot=$p->{slot};++$slot while $taken{"$id-AbsCmd$slot"};
        return "$id-AbsCmd$slot";
    };
    if ($op eq 'options'){
        my (@choices,@refs);
        my %present=map {my $k=$_;$k=~s/-AbsCmd\d+$//;($k=>1)} split /,/,($r->{'.Device_Affected'}//'');
        for my $d (sort keys %defs){
            if (($defs{$d}{TYPE}//'') eq 'MSwitch' && $d ne $n && ReadingsVal($d,'.Device_Affected','')=~/(?:^|,)\Q$old\E-AbsCmd\d+(?:,|$)/){push @refs,$d}
            next unless $compatible->($p,$d,$n);
            my $alias=AttrVal($d,'alias','');
            my $why=lc($alias) eq lc($old)?'Alias entspricht dem alten Namen':lc($d) eq lc($old)?'Gleicher Name bis auf Groß- und Kleinschreibung':'';
            push @choices,{name=>$d,alias=>$alias,type=>$defs{$d}{TYPE},why=>$why,newBranch=>$branchFor->($d),used=>$present{$d}//0};
        }
        $p->{offered}={map {$_->{name}=>($defs{$_->{name}}{FUUID}//'')} @choices};
        for(@fields){s/#\[sp\]/ /g;s/#\[nl\]/\n/g}
        $learnedTarget->($old,\@choices);
        return {device=>$n,status=>'options',choices=>\@choices,refs=>\@refs,fields=>\@fields};
    }
    return unless $p->{offered};
    my $new;
    if ($op eq 'replace'){
        return unless defined $id && exists $p->{offered}{$id} && $compatible->($p,$id,$n)
            && ($defs{$id}{FUUID}//'') eq $p->{offered}{$id};
        $new=$branchFor->($id);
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
        my $group=$MSwitch_Diag_Repair && ($MSwitch_Diag_Repair->{kind}//'') eq 'group';
        my $target=$group || ($MSwitch_Diag_Repair && ($MSwitch_Diag_Repair->{kind}//'') eq 'target');
        my $guidedConfirm=$MSwitch_Diag_Repair && ($MSwitch_Diag_Repair->{kind}//'') eq 'guided' && !($last && $last->{central});
        return $err unless ($guidedConfirm ? (@_==6 && $op eq 'confirm' && $choice eq $MSwitch_Diag_Repair->{preview}{pick}) : $target ? (@_==5 || @_==6) : @_==4) && !MSwitch_Diag_OnceLocked() && $last && $MSwitch_Diag_Repair
            && $last->{repair} && $last->{device} eq $n && ($last->{repair}{token}//$last->{runId}) eq $id
            && $defs{$n}==$h && (MSwitch_Diag_OnceEligible($n) || $last->{central} || ($target && $last->{jumpOnce}))
            && ($data{MSwitch}{runningbackup}//'') ne 'ja' && !$h->{helper}{mswTestRun}
            && !$h->{helper}{mswRefreshBusy} && ($h->{helper}{mode}//'') ne 'absorb';
        my ($r,$attrs,$sig)=MSwitch_Diag_ConfigSnapshot($h);
        return $err unless $sig eq $MSwitch_Diag_Repair->{sig};
        my $storage=($MSwitch_Diag_Repair->{kind}//'') eq 'storage';
        my $timer=($MSwitch_Diag_Repair->{kind}//'') eq 'timer';
        my $guidedEdit=($MSwitch_Diag_Repair->{kind}//'') eq 'guided';
        my $key=$guidedEdit?$last->{repair}{editKey}:$storage?'.Trigger_log':$timer?$last->{repair}{branch}:'.Device_Affected_Details_new';
        my $moveConfig=$guidedEdit && $key eq 'CFGFN';
        my $attrEdit=$guidedEdit && $key=~/^MSwitch_/;
        $timer=1 if $guidedEdit && $key=~/^\.Trigger_time_[1-5]$/;
        if(my $pick=$last->{repair}{pick}){
            my $check=$selectPlan->($h,$r,$attrs,$sig,$pick);
            return $err unless $check && ($check->{hex}//'') eq ($MSwitch_Diag_Repair->{hex}//'');
        }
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
        if (!$target) {
            require File::Path; require File::Spec; require File::Temp;
            my $dir=File::Spec->catdir(AttrVal('global','backupdir','restoreDir'),'MSwitch','Level8');
            File::Path::make_path($dir,{mode=>0700}) unless -d $dir;
            my $copy=MSwitch_Backup_SaveDevice($h,'rename');
            return $err unless $copy && ($moveConfig ? index(MSwitch_Asc($copy),"#N -> $n")>=0 : index(MSwitch_Asc($copy),($attrEdit?"#A ":"#S ")."$key -> ")>=0);
            $MSwitch_Diag_Repair->{backup}=MSwitch_Backup_Version($dir,$n,$copy) or return $err;
        }
        my $old=$moveConfig?$h->{CFGFN}:$attrEdit?$attrs->{$key}:$group?$attrs->{MSwitch_Device_Groups}:ReadingsVal($n,$key,'');
        my $plan=$last->{repair};
        my $new=$MSwitch_Diag_Repair->{hex};
        if ($key eq '.Device_Affected_Details_new') {
            my ($complete,undef,$rowError)=MSwitch_Structure_StoredRows($new,1);
            return $err if $rowError;
            $new=$complete;
        }
        my $step=($MSwitch_Diag_Repair->{step}//0)+1;
        $MSwitch_Diag_Repair=undef;
        delete $last->{repair};
        # Nur das verifizierte Feld aendert sich. Keine Events oder neuen Assoziationen.
        my $writeAttr=sub {
            my ($value)=@_;
            my $error=length($value)?CommandAttr(undef,"$n $key $value"):CommandDeleteAttr(undef,"$n $key");
            die if length($error//'') || AttrVal($n,$key,'') ne $value;
        };
        my $ok=eval {
            if($moveConfig){
                my $info=MSwitch_ImportInfo($h,0);
                die unless $info && $info->{policy} eq 'confirm' && $diagHash->($info->{stamp}) eq $new && $old eq $plan->{before};
                delete $h->{CFGFN};
                addStructChange('modify',$n,"$n MSwitch CFGFN");
            }elsif($attrEdit){
                $writeAttr->($new);
            }elsif($group){
                my $error=CommandAttr(undef,"$n MSwitch_Device_Groups $new");
                die if length($error//'') || AttrVal($n,'MSwitch_Device_Groups','') ne $new
                    || ReadingsVal($n,'MSGroup_'.$plan->{branch},'') ne $pending->{reading};
            }else{
            if($target){
                readingsSingleUpdate($h,'.Device_Affected',$pending->{list},0);
                die unless ReadingsVal($n,'.Device_Affected','') eq $pending->{list};
            }
            readingsSingleUpdate($h,$key,$new,0);
            die unless ReadingsVal($n,$key,'') eq $new;
            if($key eq '.Distributor'){
                delete $h->{helper}{eventtoid};
                MSwitch_LoadDistributor($h,$n);
            }
            if($timer){
                delete $h->{helper}{config};
                MSwitch_Timer_Create($h) unless IsDisabled($n);
            }
            }
            1;
        };
        if (!$ok) {
            if($moveConfig){
                $h->{CFGFN}=$old;
                return MSwitch_UI_JSON({device=>$n,status=>'failed',backup=>$pending->{backup}});
            }
            if($attrEdit){
                eval {$writeAttr->($old)} if AttrVal($n,$key,'') eq $new;
                return MSwitch_UI_JSON({device=>$n,status=>'failed',backup=>$pending->{backup}});
            }
            if($group){
                eval {CommandAttr(undef,"$n MSwitch_Device_Groups $old")} if AttrVal($n,'MSwitch_Device_Groups','') eq $new;
                return MSwitch_UI_JSON({device=>$n,status=>'failed',backup=>$pending->{backup}});
            }
            eval {readingsSingleUpdate($h,'.Device_Affected',$r->{'.Device_Affected'},0)} if $target;
            eval { readingsSingleUpdate($h,$key,$old,0) } if ReadingsVal($n,$key,'') eq $new;
            eval {delete $h->{helper}{eventtoid}; MSwitch_LoadDistributor($h,$n)} if $key eq '.Distributor';
            eval {MSwitch_Timer_Create($h)} if $timer && !IsDisabled($n);
            return MSwitch_UI_JSON({device=>$n,status=>'failed'});
        }
        my $learnOK=($guidedEdit||$group)&&!$plan->{testLabel}?1:$feedback->($plan,$n,'accepted',$choice);
        delete $data{MSwitch}{$n}{Device_Affected_Details};
        delete $data{MSwitch}{$n}{TCond};
        delete $h->{helper}{mswConfigDiag};
        if($guidedEdit){
            delete $h->{helper}{config};
            eval {MSwitch_UpdateAssociations($h)};
        }
        if($target){
            delete $h->{helper}{$_} for qw(config eventtoid);
            eval {MSwitch_UpdateAssociations($h)};
        }
        # Für jede gespeicherte Reparatur dieselbe rein lesende Nachprüfung.
        # Nicht anhand von CMD/Text im Browser raten, welche Warnung entfallen ist.
        my ($scan,$scanLines)=eval {my ($rr,$aa)=MSwitch_Diag_ConfigSnapshot($h);MSwitch_Diag_ConfigScan($h,$rr,$aa)};
        my $rechecked=defined($scan) && ref($scanLines) eq 'ARRAY' && $scan =~ /FEHLER [0-9]+ . WARNUNG [0-9]+/ ? 1 : 0;
        if($rechecked){
            $last->{findings}=[map {my ($severity,$code,$where,$message)=split / \| /,$_,4;
                +{severity=>$severity,code=>$code,where=>$where,message=>substr($message//'',0,320)}} grep {/^(FEHLER|WARNUNG) \| /} @$scanLines];
        } else {
            $scan='Nachprüfung fehlgeschlagen; bisherige Befunde bleiben erhalten.';
        }
        # Jeder Schritt bekommt eine eigene Kennung. Alte Klicks bleiben wirkungslos.
        my $next=eval {
            my ($current,$a,$signature)=MSwitch_Diag_ConfigSnapshot($h);
            my %expected=%$r;
            $expected{$key}=$new unless $moveConfig || $storage || $group || $attrEdit;
            if($attrEdit){if(length $new){$attrs->{$key}=$new}else{delete $attrs->{$key}}}
            $attrs->{MSwitch_Device_Groups}=$new if $group;
            $expected{'.Device_Affected'}=$pending->{list} if $target && !$group;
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
        my $where=$guidedEdit?"$key | $plan->{branch} | $plan->{code}":$group?"Gruppe $plan->{branch} | $op":$timer?$key:$target?"Zweig $plan->{branch} (ID $plan->{id})":$storage?'Permanente Eventspeicherung (.Trigger_log), Liste und Trigger unveraendert':"Zweig $plan->{branch} (ID $plan->{id}) CMD$plan->{cmd} | $plan->{field}";
        my $shownBefore=$target && !$group ? $plan->{branch} : $plan->{before};
        my $shownAfter=($plan->{code}//'') eq 'GRUPPE_UNGENUTZT' ? 'Gruppe entfernt' : $plan->{after};
        my $entry="$stamp [8] AUTOKORREKTUR $step $plan->{number} | $n | $last->{runId} | $where | gespeichert".
            "\n  Vorher: $shownBefore\n  Nachher: $shownAfter\n  Weitere Korrekturvorschläge: ".($next ? $next->{preview}{remaining} : 0);
        $entry.="\n  Testregel aus simulierten Belegen: $plan->{testLabel}" if $plan->{testLabel};
        $entry.="\n  Erlernte Regel: $plan->{rule} | verifizierte Beispiele: ".($plan->{evidence}//0) if ($plan->{source}//'') eq 'learned' && !$plan->{testLabel};
        if ($next && ($next->{preview}{source}//'') eq 'learned') {
            $entry.="\n  Naechster Vorschlag: $next->{preview}{number} ".($next->{preview}{testLabel}||$next->{preview}{rule})." | Bestaetigung erforderlich.";
        }
        $entry.="\n  Rücksetzpunkt: $pending->{backup}\n  Nachprüfung: $scan";
        $entry.="\n  WARNUNG: Lernstatistik nicht gespeichert." unless $learnOK;
        my $logged=eval {
            local $data{MSwitch}{Log}=$n;
            local $h->{helper}{aktivelog}='off';
            MSwitch_Log_WriteDevice($h,$entry,$last->{central} || ($target && $last->{jumpOnce}));
        };
        $entry.="\n  WARNUNG: Schreiben ins Device-Log fehlgeschlagen." unless $logged;
        $entry.="\n  ".join("\n  ",@$scanLines) if $rechecked && @$scanLines;
        $last->{report}.="\n$entry\n";
        if ($rechecked && $scan =~ /FEHLER ([0-9]+) . WARNUNG ([0-9]+)/) {
            my ($e,$w)=($1,$2);
            my $rt=$last->{runtimeState}||'';
            MSwitch_Diag_Known($n,$e || $rt eq 'error'?'error':$w || $rt?'warning':'ok');
        }
        return MSwitch_UI_JSON({device=>$n,view=>MSwitch_Diag_View($n),status=>'applied',rechecked=>$rechecked,updatedField=>($guidedEdit && $timer?$new:''),findings=>$last->{findings},repair=>$last->{repair},entry=>$entry,report=>$last->{report}});
};

# Lokale Muster enthalten begrenzte Feldbeispiele. Standardexport nur mit Basisregeln und Hashwerten.
# Neue IDs werden erst nach zwei verschiedenen, verifizierten Beispielen aktiv.
my %ruleIds=map {$_=>1} qw(delay_pad_hour delay_seconds_short_hour delay_seconds_long_hour delay_trim delay_comma delay_pad_minute delay_pad_second);
my $intensive=sub { !$mswIsolatedLearningTest && main::MSwitch_C2Learning("profile",'standard') eq 'aggressive' };
my %baseNames=(cmd_unreached=>1542,invalid_numeric_suffix=>1540,
 mix_precedence=>1500,day_outside=>1501,day_csv=>1502,day_word=>1503,state_tail=>1504,state_head=>1505,time_equal=>1506,time_disjoint=>1507,time_subset=>1508,days_disjoint=>1509,self_order=>1510,self_equal=>1511,self_unequal=>1512,text_as_number=>1513,regex_star=>1514,regex_partial=>1515,event_value=>1516,event_missing=>1517,reading_default=>1518,doif_quoted=>1519,
 cmp_text=>1000,cmp_num=>1001,cmp_literal_num=>1184,cmp_literal_text=>1185,cmp_quoted_num=>1191,cmp_unquoted_text=>1192,cmp_state_quotes=>1220,cmp_state_op=>1221,cmp_decimal_point=>1222,cmp_time_window=>1223,cmp_smart_quotes=>1224,cmp_number_quotes=>1225,cmp_state_case=>1226,cmp_literal_mixed=>1260,cmp_order_sign=>1261,cmp_strict_sign=>1262,cmp_split_sign=>1263,cmp_state_close=>1264,cmp_state_open=>1265,cmp_unit_text=>1266,cmp_state_sql=>1267,cmp_window_brackets=>1268,cmp_or_text=>1300,cmp_and_text=>1301,cmp_or_num=>1302,cmp_and_num=>1303,cmp_range_rhs=>1304,cmp_empty=>1305,cmp_sort_num=>1306,cmp_state_list=>1307,cmp_state_pair=>1308,cmp_range_chain=>1309,evt_quote=>1340,evt_text=>1341,evt_wrap=>1342,evt_decimal=>1343,evt_number=>1344,evt_regex_op=>1345,evt_regex_text=>1346,clock_join=>1347,clock_logic=>1348,perl_read_name=>1349,evt_alternative=>1380,evt_range=>1381,evt_num_list=>1382,clock_read_join=>1383,
 clock_short=>1002,clock_pad=>1003,clock_space=>1004,
 dur_pad=>1005,dur_space=>1006,dur_fraction=>1007,
 dur_s=>1008,dur_min=>1009,dur_h=>1010,dur_ms=>1011,
 dur_mixed=>1012,dur_colon=>1013,dur_plus=>1014,
 rep_count=>1015,rep_decimal=>1016,rep_unit=>1017,rep_time=>1018,rep_space=>1019);
my $baseFix=sub {
 my ($kind,$raw)=@_;return unless defined $raw && length($raw)<=64;
 my $x=$raw;$x=~s/\A[ \t]+|[ \t]+\z//g;
 if($kind eq 'count'){return ['rep_count',$1] if $x=~/\A\+?([0-9]{1,5})(?:[.,]0+)?\z/ && $raw ne $1;return}
 if($kind eq 'clock'){
  return unless $x=~/\A([0-9]{1,2}) *: *([0-9]{1,2})(?: *: *([0-9]{1,2}))?\z/;
  my ($a,$b,$c)=($1,$2,$3);return if $a>23 || $b>59 || ($c//0)>59;
  my $y=sprintf('%02d:%02d:%02d',$a,$b,$c//0);
  return $raw eq $y?undef:[!defined($c)?'clock_short':$raw=~/\s/?'clock_space':'clock_pad',$y];
 }
 my ($id,$y);my $rep=$kind eq 'repeat';
 if($x=~/\A([0-9]{1,2}) *: *([0-9]{1,2}) *: *([0-9]{1,2})([.,][0-9]{1,6})?\z/){
  my ($a,$b,$c,$q)=($1,$2,$3,$4);return if $b>59 || $c>59;
  if($rep || defined $q){$y=''.($a*3600+$b*60+$c);$y.='.'.substr($q,1) if defined $q;$id=$rep?'rep_time':'dur_colon'}
  else{$y=sprintf('%02d:%02d:%02d',$a,$b,$c);$id=$raw=~/\s/?'dur_space':'dur_pad'}
 }elsif($x=~/\A([0-9]{1,8}(?:[.,][0-9]{1,3})?) *(ms|s|sek|sec|min|h|std)\.?\z/i){
  my ($n,$u)=($1,lc $2);$n=~tr/,/./;$u='h' if $u eq 'std';$u='s' if $u=~/^se/;
  $id=$rep?'rep_unit':'dur_'.$u;$y=sprintf('%.6f',$n*({ms=>0.001,s=>1,min=>60,h=>3600}->{$u}));$y=~s/0+\z//;$y=~s/\.\z//;
 }elsif($x=~/\A(?:([0-9]{1,2}) *h *)?(?:([0-9]{1,3}) *min *)?(?:([0-9]{1,3}) *s)?\z/i && length $x){
  $y=''.(($1//0)*3600+($2//0)*60+($3//0));$id=$rep?'rep_unit':'dur_mixed';
 }elsif($x=~/\A\+?(?:[0-9]{1,8})?[.,][0-9]{1,6}\z|\A\+?[0-9]{1,8}\z/){
  $y=$x;$y=~s/^\+//;$y=~tr/,/./;$y=~s/^\./0./;
  $id=$rep?($x=~/,/?'rep_decimal':'rep_space'):($x=~/^\+/?'dur_plus':$x=~/^[.,]/?'dur_fraction':'dur_space');
 }
 return unless defined $y && $y ne $raw && (!$rep || $y>0);
 return [$id,$y];
};
my %kinds=(%baseNames,%ruleIds,map {$_=>1} qw(target condition reading reference command argument timer delay storage));
die 'MSwitch rule registry mismatch' if keys(%kinds)!=keys(%ruleNo) || grep {!exists $ruleNo{$_}} keys %kinds;
my $ruleOptions=sub {
    my ($x,$mode)=@_;
    return () unless $mode =~ /\Adelay[012]\z/ && length($x)<=32;
    my @out;
    if ($x =~ /\A([0-9]):([0-5][0-9]):([0-5][0-9])\z/) {
        my ($h,$m,$s)=($1,$2,$3);
        push @out,['delay_pad_hour',sprintf('%02d:%02d:%02d',$h,$m,$s)];
        push @out,['delay_seconds_short_hour',sprintf('%d',$h*3600+$m*60+$s)] if $h*3600+$m*60+$s>0;
    }
    if ($x =~ /\A([0-9]{3}):([0-5][0-9]):([0-5][0-9])\z/) {
        push @out,['delay_seconds_long_hour',sprintf('%d',$1*3600+$2*60+$3)];
    }
    if ($x =~ /\A *([0-9]+(?:\.[0-9]+)?|[0-9]{2}:[0-5][0-9]:[0-5][0-9]) *\z/ && $1 ne $x) {
        push @out,['delay_trim',$1];
    } elsif ($x =~ /\A([0-9]+),([0-9]+)\z/){
        push @out,['delay_comma',"$1.$2"];
    } elsif ($x =~ /\A(\d\d):(\d):([0-5]\d)\z/){
        push @out,['delay_pad_minute',"$1:0$2:$3"];
    } elsif ($x =~ /\A(\d\d):([0-5]\d):(\d)\z/){
        push @out,['delay_pad_second',"$1:$2:0$3"];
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
our $mswLearningLabPath;
my $rulePath=sub {
    return $mswLearningLabPath if defined $mswLearningLabPath;
    require File::Spec;
    return File::Spec->catfile(AttrVal('global','modpath','.'),'log','MSwitch_Diag8_Rules.json');
};
# Neu: Nur vorgegebene Regeln, begrenzte Zähler und Hashwerte zulassen.
my $cleanMemory=sub {
    my ($raw)=@_;
    die 'format' unless ref($raw) eq 'HASH';
    my $out={};
    for my $kind (keys %$raw){
        die 'kind' unless $kinds{$kind};
        my $item=$raw->{$kind};
        die 'entry' unless ref($item) eq 'HASH';
        my $e=$out->{$kind}={};
        for my $k(qw(accepted rejected returned checked disabled)){
            my $v=$item->{$k}//0;
            die 'counter' unless $v=~/\A\d{1,8}\z/ && ($k ne 'disabled'||$v<=1);
            $e->{$k}=0+$v;
        }
        for my $k(qw(pairs watch)){
            my $map=$item->{$k}||{};
            die 'map' unless ref($map) eq 'HASH' && keys(%$map)<=16;
            for my $key(keys %$map){
                die 'hash' unless $key=~/\A[a-f0-9]{64}\z/ && $map->{$key}=~/\A[a-f0-9]{64}\z/;
                $e->{$k}{$key}=$map->{$key};
            }
        }
    }
    return $out;
};

# Neu: Beschränkte Grammatik für manuell korrigierte Einzelwerte.
my $atom=qr/[A-Za-z0-9_][A-Za-z0-9_.-]{0,47}/;
my $unquote=sub {
    my $v=shift;
    $v=~s/#\[sp\]/ /g;$v=~s/#\[dp\]/:/g;
    $v=~s/#\[EK1\]/(/g;$v=~s/#\[EK2\]/)/g;
    return $v;
};
# Nur geschlossene, typisierte Vergleiche. Keine Auswertung von Anwendercode.
# Nur abgeschlossene Vergleiche. Keine Ersetzung innerhalb von Text, Perl oder Readingnamen.
my $fixedNumber=qr/[+-]?(?:0|[1-9][0-9]{0,7})(?:\.[0-9]{1,6})?/;
my $fixedString=qr/"[a-zA-Z0-9_.: =-]{0,80}"|'[a-zA-Z0-9_.: =-]{0,80}'/;
my $literalEqual=sub {
 my $x=$unquote->(shift);return if length($x)>240;
 $x=~s/^\s+|\s+$//g;
 my $depth=0;
 while($x=~/^\(\s*(.*?)\s*\)$/){$x=$1;return if ++$depth>12}
 my ($kind,$op,$left,$right,$truth);
 if($x=~/\A($fixedNumber)\s*=\s*($fixedNumber)\z/){
  ($left,$right)=($1,$2);$truth=$left==$right;($kind,$op)=('cmp_literal_num','==');
 }elsif($x=~/\A($fixedString)\s*=\s*($fixedString)\z/){
  ($left,$right)=($1,$2);$truth=substr($left,1,-1) eq substr($right,1,-1);($kind,$op)=('cmp_literal_text','eq');
 }else{return}
 return [$truth?1:0,('(' x $depth)."$left $op $right".(')' x $depth),$kind];
};
# Nur konstante Operanden. Bei Formatwechsel niemals den Operator wechseln.
my $mixedLiteral=sub {
 my $x=$unquote->(shift);return if length($x)>240;
 $x=~s/^\s+|\s+$//g;my $d=0;
 while($x=~/^\(\s*(.*?)\s*\)$/){$x=$1;return if ++$d>12}
 return unless $x=~/\A($fixedString|$fixedNumber)\s*(==|!=|>=|<=|>|<|eq|ne)\s*($fixedString|$fixedNumber)\z/;
 my ($a,$op,$b)=($1,$2,$3);
 my $qa=$a=~/^['"]/;my $qb=$b=~/^['"]/;
 my $text=$op eq 'eq'||$op eq 'ne';
 return if $text ? ($qa && $qb) : (!$qa && !$qb);
 my $l=$qa?substr($a,1,-1):$a;my $r=$qb?substr($b,1,-1):$b;
 my $kind=$text?'cmp_unquoted_text':'cmp_quoted_num';
 if(!$text && ($l!~/\A$fixedNumber\z/ || $r!~/\A$fixedNumber\z/)){
  my $plain=qr/[+-]?(?:\d+(?:\.\d*)?|\.\d+)(?:[eE][+-]?\d+)?/;
  return {key=>($l=~/\A$plain\z/ && $r=~/\A$plain\z/?1195:1196)};
 }
 if($text){
  return {key=>1194} if (!$qa && $a!~/\A-?(?:0|[1-9]\d*)\z/) || (!$qb && $b!~/\A-?(?:0|[1-9]\d*)\z/) || $a eq '-0'||$b eq '-0';
  $l=qq{"$l"};$r=qq{"$r"};
 }
 my $plain="$l $op $r";
 return {kind=>$kind,key=>$text?1194:1193,plain=>$plain,out=>('(' x $d).$plain.(')' x $d)};
};
# Statische Prüfung einfacher MSwitch-Ausdrücke. Keine Anwenderfunktionen ausführen.
my @extraIds=qw(mix_precedence day_outside day_csv day_word state_tail state_head time_equal time_disjoint time_subset days_disjoint self_order self_equal self_unequal text_as_number regex_star regex_partial event_value event_missing reading_default doif_quoted invalid_numeric_suffix);
# Statische Prüfung mit letztem Readingstand, kein eval.
my $extraCondition=sub {
 my ($raw,$h)=@_;my $x=$unquote->($raw//'');return if length($x)>768||$x=~/[{}\\\n;]/;
 $x=~s/^\s+|\s+$//g;
 my $hit=sub {my ($i,$sev,$out)=@_;return {rule=>$extraIds[$i],code=>'MSW_INPUT_'.$baseNames{$extraIds[$i]},sev=>$sev||'WARNUNG',out=>$out,help=>'c'.(20+$baseNames{$extraIds[$i]})}};
 my $rd=qr/\[[\w.-]+:[\w.-]+(?::d)?\]/;
 my $tm=qr/(?:[01]\d|2[0-3]):[0-5]\d/;
 my $win=qr/\[$tm-$tm(?:\|[1-7]+)?\]/;
 my $ev=qr/\$(?:EVENT|EVTFULL|EVTPART[123])/;
 my $op=qr/(?:==|!=|[<>]=?)/;
 my $val=qr/(?:$fixedNumber|$fixedString)/;
 # Ungueltiger Zahlenrest. Gültige Perl-Zahlen und Operatoren ausnehmen.
 my $plain=$x;
 $plain=~s/$fixedString/""/g;
 while($plain=~/(?:\A|\(|\s+(?i:AND|OR)\s+|&&|\|\|)\s*(?:$rd|$ev|$fixedNumber)\s*(?:$op|=|eq|ne)\s*([+-]?\d+(?:\.\d+)?[A-Za-z_][A-Za-z_0-9]*)(?=\s*(?:\z|\)|(?i:AND|OR)\b|&&|\|\|))/g){
  my $v=$1;
  return $hit->(20,'FEHLER') unless $v=~/\A[+-]?(?:0[xX][a-fA-F0-9_]+|0[bB][01_]+|0[oO][0-7_]+|\d[\d_]*(?:\.\d[\d_]*)?(?:[eE]\d[\d_]*)?|\d+(?:x|eq|ne|lt|gt|le|ge)\d+)\z/;
 }
 my $atom=qr/(?:$win|(?:$rd|$ev)\s*(?:eq|ne|$op)\s*$val)/;
 if($x=~/\A$atom(?:\s+(?i:AND|OR|&&|\|\|)\s+$atom){2,12}\z/){
  my $t=$x;$t=~s/$atom/ X /g;return $hit->(0) if $t=~/(?:AND|&&)/i && $t=~/(?:OR|\|\|)/i;
 }
 if($x=~/\A\[($tm-$tm)\]\|([1-7]{1,7})\z/){return $hit->(1,'FEHLER',"[$1|$2]")}
 if($x=~/\A\[($tm-$tm)\|([1-7](?:\s*,\s*[1-7]){1,6})\]\z/){
  my ($w,$d)=($1,$2);$d=~s/[,\s]//g;return $hit->(2,'WARNUNG',"[$w|$d]");
 }
 return $hit->(3) if $x=~/\A\[$tm-$tm\|[A-Za-z]{1,16}\]\z/;
 if($x=~/\A($rd|$ev)\s*(eq|ne)\s*(["'])( *)((?i:on|off|open|closed|active|inactive|present|absent))( *)\3\z/){
  my ($a,$o,$q,$pre,$v,$post)=($1,$2,$3,$4,$5,$6);
  return $hit->($pre?5:4,'WARNUNG',"$a $o $q$v$q") if $pre||$post;
 }
 return $hit->(6) if $x=~/\A\[($tm)-\1(?:\|[1-7]+)?\]\z/;
 if($x=~/\A($win)\s+(AND|OR|&&|\|\|)\s+($win)\z/i){
  my ($a,$j,$b)=($1,uc($2),$3);
  my ($l,$u,$days)=$a=~/\[($tm)-($tm)(?:\|(\d+))?\]/;
  my ($p,$q,$other)=$b=~/\[($tm)-($tm)(?:\|(\d+))?\]/;
  return if $l eq $u || $p eq $q;
  if($j eq 'AND'||$j eq '&&'){
   if($l lt $u && $p lt $q && defined $days && defined $other){
    return $hit->(9,'FEHLER') unless grep {index($other,$_)>=0} split //,$days;
   }
   my $ranges=sub {my ($s,$e)=@_;return $s lt $e?([$s,$e]):([$s,'24:00'],['00:00',$e])};
   for my $one($ranges->($l,$u)){for my $two($ranges->($p,$q)){
    return unless $one->[1] lt $two->[0] || $two->[1] lt $one->[0];
   }}
   return $hit->(7,'FEHLER');
  }
  if(($days//'') eq ($other//'') && $l lt $u && $p lt $q){
   return $hit->(8,'HINWEIS',$a) if $l le $p && $u ge $q;
   return $hit->(8,'HINWEIS',$b) if $l ge $p && $u le $q;
  }
 }
 if($x=~/\A($rd)\s*($op|eq|ne|gt|lt|ge|le)\s*\1\z/){
  my $o=$2;return $hit->(12,'FEHLER') if $o eq 'ne'||$o eq '!=';
  return $hit->(10,'FEHLER') if $o=~/^(?:gt|lt|>|<)$/;
  return $hit->(11);
 }
 if($x=~/\A\[([\w.-]+):([\w.-]+)\]\s*$op\s*$fixedNumber\z/){
  my $v=ReadingsVal($1,$2,'')//'';
  return $hit->(13) if $v=~/\A(?:on|off|open|closed|active|inactive|present|absent|locked|unlocked)\z/i;
 }
 if($x=~m{\A(?:$ev|$rd)\s*(?:=~|!~)\s*m?/([A-Za-z0-9_:-]{2,50})(\*?)/i?\z}){
  return $hit->($2?14:15,$2?'WARNUNG':'HINWEIS');
 }
 my $get=sub {return (($h->{READINGS}||{})->{$_[0]}||{})->{VAL}//''};
 if($x=~/\A\$EVENT\s*(eq|ne)\s*($fixedString)\z/){
  my ($o,$v)=($1,$2);my $part=$get->('EVTPART3');
  return $hit->(16,'WARNUNG',"\$EVTPART3 $o $v") if length($part)&&substr($v,1,-1) eq $part && $get->('EVENT') eq $get->('EVTPART2').':'.$part;
 }
 if($x=~/\A\$EVTPART3\s*(?:eq|ne|$op)\s*$val\z/){
  return $hit->(17) if $get->('EVTFULL')=~/\A[^:]+:[^:]+\z/ && !length($get->('EVTPART3'));
 }
 return $hit->(18) if $x=~/\AReadingsVal\(\s*$fixedString\s*,\s*$fixedString\s*,\s*(?:""|'')\s*\)\s*$op\s*$fixedNumber\z/;
 if($x=~/\A\[(["'])([\w.-]+):([\w.-]+)\1\](\s*(?:eq|ne|$op)\s*$val)\z/){
  my ($d,$r,$tail)=($2,$3,$4);my $known=defined ReadingsVal($d,$r,undef);
  return $hit->(19,'WARNUNG',$known?"[$d:$r]$tail":undef);
 }
 return;
};

my $fieldMistake=sub {
 my $x=$unquote->(shift);return if length($x)>512 || $x=~/[{}\\\n;]/;
 $x=~s/^\s+|\s+$//g;my $depth=0;
 while($x=~/^\(\s*(.*?)\s*\)$/){$x=$1;return if ++$depth>12}
 my $issue=sub {my ($key,$rule,$out,$sev)=@_;return {key=>$key,rule=>$rule,code=>'MSW_INPUT_'.$key,sev=>$sev||'FEHLER',out=>defined($out)?('(' x $depth).$out.(')' x $depth):undef}};
 my $rd=qr/\[[A-Za-z0-9_.-]+:[A-Za-z0-9_.-]+\]/;
 my $nr=qr/\[[A-Za-z0-9_.-]+:[A-Za-z0-9_.-]+(?::d)?\]/;
 my $state=qr/(?:on|off|open|closed|present|absent|active|inactive|true|false|locked|unlocked)/i;
 # Nur statische Muster. Keine Events, Funktionen oder Regex des Anwenders ausführen.
 my $ev=qr/\$(?:EVENT|EVTFULL|EVTPART[123])/i;
 if($x=~/\A($ev)\s*(eq|ne|==|!=|=)\s*($state)\z/){
  my ($e,$o,$v)=($1,$2,$3);my $op=$o eq 'ne'||$o eq '!='?'ne':'eq';
  return $issue->(1340,'evt_quote',qq{$e $op "$v"});
 }
 if($x=~/\A($ev)\s*(==|!=|=|EQ|NE)\s*(["'])($state)\3\z/){
  my ($e,$op,$v)=($1,$2 eq '!='||$2 eq 'NE'?'ne':'eq',$4);
  return $issue->(1341,'evt_text',qq{$e $op "$v"});
 }
 if($x=~/\A"($ev)"\s*(eq|ne)\s*($fixedString)\z/){
  return $issue->(1342,'evt_wrap',"$1 $2 $3");
 }
 if($x=~/\A($ev)\s*(==|!=|<=|>=|<|>)\s*([+-]?(?:0|[1-9]\d{0,7})),(\d{1,6})\z/){
  return $issue->(1343,'evt_decimal',"$1 $2 $3.$4");
 }
 if($x=~/\A($ev)\s*=\s*($fixedNumber)\z/){
  my $v="$1 == $2";
  return $issue->(1344,'evt_number',$v,$x=~/ = /?'WARNUNG':'FEHLER');
 }
 if($x=~m{\A($ev|$rd)\s*(~=|~!)\s*(m?/\^?[a-zA-Z0-9_: -]{1,60}(?:\.\*)?\$?/i?)\z}){
  my ($e,$op,$v)=($1,$2 eq '~='?'=~':'!~',$3);return $issue->(1345,'evt_regex_op',"$e $op $v");
 }
 if($x=~/\A($ev|$rd)\s*(eq|ne)\s*(["'])([a-zA-Z0-9_:-]{1,60})\.\*\3\z/){
  my ($e,$op,$v)=($1,$2 eq 'eq'?'=~':'!~',$4);return $issue->(1346,'evt_regex_text',"$e $op /^$v/",'WARNUNG');
 }
 return $issue->(1350,undef,undef,'WARNUNG') if $x=~/\A\$EVTPART(?:0|[4-9]|\d{2,})\b/i;
 if($x=~/\A($ev)\s*(eq|ne)\s*($fixedString)\s+(OR|AND)\s+($fixedString)\z/i){
  my ($e,$op,$v,$j,$w)=($1,lc($2),$3,uc($4),$5);
  return $issue->(1310) if ($op eq 'eq')!=($j eq 'OR');
  return $issue->(1380,'evt_alternative',"$e $op $v $j $e $op $w");
 }
 if($x=~/\A($ev)\s*([<>]=?)\s*($fixedNumber)\s+(AND|OR)\s*([<>]=?)\s*($fixedNumber)\z/i){
  return $issue->(1381,'evt_range',"$1 $2 $3 ".uc($4)." $1 $5 $6");
 }
 if($x=~/\A($ev)\s*(==|!=)\s*($fixedNumber)\s+(OR|AND)\s+($fixedNumber)\z/i){
  my ($e,$op,$v,$j,$w)=($1,$2,$3,uc($4),$5);
  return $issue->(1310) if ($op eq '==')!=($j eq 'OR');
  return $issue->(1382,'evt_num_list',"$e $op $v $j $e $op $w");
 }
 return if $x=~/\$/;
 my $tm=qr/(?:[01]\d|2[0-3]):[0-5]\d/;
 return $issue->(1384,undef,undef,'WARNUNG') if $x=~/\A\[$tm(?:\||\(DAYS\))[0-7]{1,7}\]\z/;
 my $window=qr/\[$tm-$tm\]/;
 my $check=qr/$rd\s*(?:(?:eq|ne)\s*$fixedString|(?:==|!=|[<>]=?)\s*$fixedNumber)/;
 if($x=~/\A($window|$check)\s*(AND|OR)\s*($window|$check)\z/i){
  my ($a,$j,$b)=($1,uc($2),$3);
  if(($a=~/^$window$/)!=($b=~/^$window$/) && $x!~/ (?:AND|OR) /i){
   return $issue->(1383,'clock_read_join',"$a $j $b");
  }
 }
 if($x=~/\A\[($tm)\]\s*-\s*\[($tm)\]\z/){
  return $issue->(1347,'clock_join',"[$1-$2]");
 }
 if($x=~/\A(\[$tm-$tm\])\s*(AND|OR)\s*(\[$tm-$tm\])\z/i){
  my $v="$1 ".uc($2)." $3";return $issue->(1348,'clock_logic',$v) unless $x=~/\] (?:AND|OR) \[/i;
 }
 if($x=~/\A(readingval|readingsval|readingnum|readingsnum)(\(\s*["][\w.-]+["]\s*,\s*["][\w.-]+["]\s*,\s*(?:$fixedNumber|$fixedString)\s*\)\s*(?:eq|ne|==|!=|<|>|<=|>=)\s*(?:$fixedString|$fixedNumber))\z/i){
  my ($fn,$args)=($1,$2);my $want=$fn=~/num\z/i?'ReadingsNum':'ReadingsVal';
  return $issue->(1349,'perl_read_name',$want.$args) if $fn ne $want && !exists $main::{$fn};
 }
 return $issue->(1351) if $x=~/\A(?:ReadingsVal|ReadingsNum)\(\s*$fixedString\s*,\s*$fixedString\s*\)\s*(?:eq|ne|==|!=|<|>|<=|>=)\s*(?:$fixedString|$fixedNumber)\z/;
 # Kurze, vollständig erkannte Verknüpfungen vor dem Zerlegen prüfen.
 my $word=qr/["'][a-zA-Z0-9_.:-]{1,48}["']/;
 if($x=~/\A($rd)\s*(eq|ne)\s*($word)\s+(OR|AND|\|\||&&)\s+($word)((?:\s+(?:OR|AND|\|\||&&)\s+$word){0,6})\z/i){
  my ($r,$op,$v,$join,$w,$tail)=($1,lc($2),$3,uc($4),$5,$6);
  my $or=$join eq 'OR'||$join eq '||';
  my @vals=($v,$w);
  while($tail=~/\s+(\S+)\s+($word)/ig){return if uc($1) ne $join;push @vals,$2}
  return if grep {substr($_,0,1) ne substr($_,-1)} @vals;
  return $issue->(1310) if ($op eq 'eq')!=$or;
  return $issue->($or?1300:1301,$or?'cmp_or_text':'cmp_and_text',join(" $join ",map {"$r $op $_"} @vals));
 }
 if($x=~/\A($nr)\s*(==|!=)\s*($fixedNumber)\s+(OR|AND|\|\||&&)\s+($fixedNumber)\z/i){
  my ($r,$op,$v,$join,$w)=($1,$2,$3,uc($4),$5);
  my $or=$join eq 'OR'||$join eq '||';
  return $issue->(1310) if ($op eq '==')!=$or;
  return $issue->($or?1302:1303,$or?'cmp_or_num':'cmp_and_num',"$r $op $v $join $r $op $w");
 }
 if($x=~/\A($nr)\s*([<>]=?)\s*($fixedNumber)\s+(AND|OR|&&|\|\|)\s*([<>]=?)\s*($fixedNumber)\z/i){
  return $issue->(1304,'cmp_range_rhs',"$1 $2 $3 ".uc($4)." $1 $5 $6");
 }
 if($x=~/\A($rd)\s*(==|!=)\s*(""|'')\z/){
  my ($r,$op)=($1,$2 eq '=='?'eq':'ne');return $issue->(1305,'cmp_empty',qq{$r $op ""});
 }
 if($x=~/\A($nr)\s+(lt|le|gt|ge)\s+($fixedNumber)\z/i){
  my ($r,$op,$n)=($1,$2,$3);my %sym=(lt=>'<',le=>'<=',gt=>'>',ge=>'>=');
  return $issue->(1306,'cmp_sort_num',"$r ".$sym{lc $op}." $n",$op eq lc($op)?'WARNUNG':'FEHLER');
 }
 if($x=~/\A($rd)\s*(eq|ne)\s*(['"])($state)\|($state)\3\z/){
  my ($r,$op,$a,$b)=($1,$2,$4,$5);my $j=$op eq 'eq'?'OR':'AND';
  return $issue->(1307,'cmp_state_list',qq{$r $op "$a" $j $r $op "$b"},'WARNUNG');
 }
 if($x=~/\A($rd)\s*(eq|ne)\s*($state)\s+(OR|AND)\s+($rd)\s*(eq|ne)\s*($state)\z/){
  return $issue->(1308,'cmp_state_pair',qq{$1 $2 "$3" $4 $5 $6 "$7"});
 }
 if($x=~/\A($fixedNumber)\s*([<>]=?)\s*($nr)\s*([<>]=?)\s*($fixedNumber)\z/){
  my ($a,$l,$r,$o,$b)=($1,$2,$3,$4,$5);my %flip=('<'=>'>','>'=>'<','<='=>'>=','>='=>'<=');
  return $issue->(1309,'cmp_range_chain',"$r $flip{$l} $a AND $r $o $b",'WARNUNG');
 }
 if($x=~/\A($fixedNumber|$fixedString)\s*=\s*($fixedNumber|$fixedString)\z/){
  my ($a,$b)=($1,$2);
  if(($a=~/^['"]/ ? 1:0) != ($b=~/^['"]/ ? 1:0)){
   for($a,$b){s/^['"]|['"]$//g}
   return $issue->(1269) unless $a=~/\A$fixedNumber\z/ && $b=~/\A$fixedNumber\z/;
   return $issue->(1260,'cmp_literal_mixed',"$a == $b") if $a==$b;
   return $issue->(1270);
  }
 }
 if($x=~/\A($nr)\s*(=>|=<|===|!==|<>|[=!<>]\s+=)\s*($fixedNumber)\z/){
  my ($r,$op,$v)=($1,$2,$3);
  my %map=('=>'=>'>=','=<'=>'<=','==='=>'==','!=='=>'!=','<>'=>'!=');
  my ($id,$rule)=$op=~/\s/?(1263,'cmp_split_sign'):length($op)==3?(1262,'cmp_strict_sign'):(1261,'cmp_order_sign');
  $op=$map{$op}//$op;$op=~s/\s+//g;
  return $issue->($id,$rule,"$r $op $v");
 }
 if($x=~/\A($rd)\s*(eq|ne)\s*['"]($state)\z/){
  return $issue->(1264,'cmp_state_close',qq{$1 $2 "$3"});
 }
 if($x=~/\A($rd)\s*(eq|ne)\s*($state)['"]\z/){
  return $issue->(1265,'cmp_state_open',qq{$1 $2 "$3"});
 }
 if($x=~/\A($rd)\s*(==|!=)\s*(['"])([+-]?\d+(?:\.\d+)?\s*(?:%|W|kW|Wh|kWh|V|A|mA|Hz|lx|hPa))\3\z/){
  my ($r,$op,$v)=($1,$2 eq '=='?'eq':'ne',$4);
  return $issue->(1266,'cmp_unit_text',qq{$r $op "$v"},'WARNUNG');
 }
 if($x=~/\A($rd)\s*(===|!==|<>|[=!]\s+=)\s*(['"])($state)\3\z/){
  my ($r,$op,$v)=($1,$2=~/^=/?'eq':'ne',$4);
  return $issue->(1267,'cmp_state_sql',qq{$r $op "$v"});
 }
 if($x=~/\A([01]\d|2[0-3]):([0-5]\d)\s*-\s*([01]\d|2[0-3]):([0-5]\d)\z/){
  return $issue->(1268,'cmp_window_brackets',"[$1:$2-$3:$4]");
 }
 if($x=~/\A($rd)\s*(eq|ne|==|!=|=)\s*($state)\z/){
  my ($r,$o,$v)=($1,$2,$3);my $op=$o eq '!='||$o eq 'ne'?'ne':'eq';
  return $issue->(1220,'cmp_state_quotes',qq{$r $op "$v"});
 }
 if($x=~/\A($rd)\s*(==|!=)\s*(['"])($state)\3\z/){
  my ($r,$op,$v)=($1,$2 eq '=='?'eq':'ne',$4);
  return $issue->(1221,'cmp_state_op',qq{$r $op "$v"});
 }
 if($x=~/\A($rd)\s*(EQ|NE)\s*(['"])($state)\3\z/){
  my ($r,$op,$v)=($1,lc($2),$4);return $issue->(1226,'cmp_state_case',qq{$r $op "$v"});
 }
 if($x=~/\A($nr)\s*(==|!=|<=|>=|<|>)\s*([+-]?(?:0|[1-9]\d{0,7})),(\d{1,6})\z/){
  return $issue->(1222,'cmp_decimal_point',"$1 $2 $3.$4");
 }
 if($x=~/\A($nr)\s*(==|!=|<=|>=|<|>)\s*(['"])($fixedNumber)\3\z/){
  return $issue->(1225,'cmp_number_quotes',"$1 $2 $4",'WARNUNG');
 }
 if($x=~/\A($rd)\s*(eq|ne)\s*(?:\xE2\x80[\x9C\x9E\x98\x9A]|[\x{201c}\x{201e}\x{2018}\x{201a}])($state)(?:\xE2\x80[\x9C\x9D\x99\x98]|[\x{201c}\x{201d}\x{2019}\x{2018}])\z/){
  return $issue->(1224,'cmp_smart_quotes',qq{$1 $2 "$3"});
 }
 if($x=~/\A\[(!?)(\d{1,2})[:.](\d{1,2})\s*-\s*(\d{1,2})[:.](\d{1,2})((?:\||\(DAYS\))[!0-7]+)?\]\z/){
  my ($neg,$h,$m,$hh,$mm,$days)=($1,$2,$3,$4,$5,$6//'');
  return $issue->(1227) if $h>24||$hh>24||$m>59||$mm>59;
  my $v=sprintf('[%s%02d:%02d-%02d:%02d%s]',$neg,$h,$m,$hh,$mm,$days);
  return $issue->(1223,'cmp_time_window',$v) if $v ne $x;
  return;
 }
 return $issue->(1228) if $x=~/\A[A-Za-z_][A-Za-z_0-9]*\z/ && $x!~/\A(?:undef|time|localtime|gmtime|rand|length|defined|wantarray|caller|shift|pop|__FILE__|__LINE__|__PACKAGE__)\z/ && !exists $main::{$x};
 return $issue->(1229) if $x=~/\A($rd)\s*(?:eq|ne)\s*[A-Za-z_]\w*\z/;
 return $issue->(1230) if $x=~/\A$nr\s*(?:==|!=|>=|<=|>|<)\s*["'][A-Za-z_][\w .-]*["']\z/;
 return $issue->(1231) if $x=~/\A$rd\s*(?:eq|ne)\s*(?:"[^"]*|'[^']*)\z/;
 return $issue->(1232) if $x=~/\A\[!?\d{1,2}:\d\d-\d{1,2}:\d\d(?:\||\(DAYS\))\d*[89]\d*\]\z/;
 return;
};
my $logic=sub {
 my $x=$unquote->(shift);return [] if length($x)>2048 || $x=~/[{}\\\n;]/;
 if($x=~/\$/){
  my $i=$fieldMistake->($x) or return [];
  return [[$i->{sev},$i->{code},MSwitch_Config_String('c'.($i->{key}+20)),$x]];
 }
 my @notes;
 my $num=$fixedNumber;
 my $rd=qr/\[[A-Za-z0-9_.-]+:[A-Za-z0-9_.-]+(?::d)?\]/;
 my $str=$fixedString;
 my $cmp=sub {
   my ($a,$op,$b)=@_;
   return $op eq '=='?$a==$b:$op eq '!='?$a!=$b:$op eq '>'?$a>$b:$op eq '<'?$a<$b:$op eq '>='?$a>=$b:$a<=$b;
 };
 my $walk;
 $walk=sub {
  my ($s,$depth)=@_;return if $depth>12;
  $s=~s/^\s+|\s+$//g;
  while($s=~/^\(([^()]*)\)$/){$s=$1;$s=~s/^\s+|\s+$//g}
  if(my $i=$fieldMistake->($s)){
   push @notes,[$i->{sev},$i->{code},MSwitch_Config_String('c'.($i->{key}+20)),$s];return {};
  }
  my $level=0;my (@or,@and);
  while($s=~/($str|$rd|\(|\)|\bAND\b|\bOR\b|&&|\|\|)/ig){
   my ($t,$pos)=($1,$-[0]);next if $t=~/^["'\[]/;
   if($t eq '('){$level++;next}if($t eq ')'){return if --$level<0;next}
   next if $level;
   push @{uc($t) eq 'OR'||$t eq '||'?\@or:\@and},[$pos,length($t)];
  }
  return if $level;
  my @cuts=@or?@or:@and;
  if(!@cuts && $s=~/^\((.*)\)$/){return $walk->($1,$depth+1)}
  if(@cuts){
   my @parts;my $at=0;
   for(@cuts){push @parts,substr($s,$at,$_->[0]-$at);$at=$_->[0]+$_->[1]}
   push @parts,substr($s,$at);return if @parts>32;
   my @terms;
   for(@parts){my $v=$walk->($_,$depth+1);return unless $v;push @terms,$v}
   my $or=scalar @or;
   for my $v(@terms){return $v if defined($v->{truth}) && !!$v->{truth}==!!$or}
   my %groups;
   for my $v(@terms){
    next unless $v->{rd};push @{$groups{$v->{rd}.'|'.$v->{type}}},$v;
   }
   for my $key(keys %groups){
    my @g=@{$groups{$key}};next unless @g>1;
    my %inv=('>'=>'<=','<'=>'>=','>='=>'<','<='=>'>','=='=>'!=','!='=>'==');
    my ($lo,$hi,$openL,$openH);my %exclude;my $bad=0;my %seen;
    for my $v(@g){
     my ($o,$n)=@$v{qw(op value)};$o=$inv{$o} if $or;
     if($seen{"$o:$n"}++){push @notes,['HINWEIS','BEDINGUNG_DOPPELT',MSwitch_Config_String('c988'),$v->{raw}]}
     if($o eq '!='){$exclude{$n}=1;next}
     if($v->{type} eq 's'){$bad=1 if defined($lo) && $lo ne $n;$lo=$n;next}
     if($o=~/^>/ || $o eq '=='){if(!defined($lo)||$n>$lo){$lo=$n;$openL=0}$openL=1 if $n==$lo && $o eq '>'}
     if($o=~/^</ || $o eq '=='){if(!defined($hi)||$n<$hi){$hi=$n;$openH=0}$openH=1 if $n==$hi && $o eq '<'}
    }
    if($g[0]{type} eq 's'){$bad=1 if defined($lo)&&$exclude{$lo}}
    elsif(defined $lo && defined $hi){$bad=1 if $lo>$hi || ($lo==$hi && ($openL||$openH||$exclude{$lo}))}
    return {truth=>$or?1:0,why=>($or?MSwitch_Config_String('c987'):MSwitch_Config_String('c986')).' · '.join($or?' OR ':' AND ',map {$_->{raw}} @g)} if $bad;
   }
   my @dynamic=grep {!defined $_->{truth}} @terms;
   return {truth=>$or?0:1,why=>$s} unless @dynamic;
   return $dynamic[0] if @dynamic==1;
   return {};
  }
  if(my $mix=$mixedLiteral->($s)){
   push @notes,['WARNUNG','VERGLEICH_TYP',MSwitch_Config_String('c'.$mix->{key}),$s];
   return {} unless defined $mix->{plain};
   $s=$mix->{plain};
  }
  if(my $bad=$literalEqual->($s)){
   my $key=$bad->[2] eq 'cmp_literal_text' ? ($bad->[0]?'c1186':'c1187') : ($bad->[0]?'c1181':'c1182');
   push @notes,['FEHLER','VERGLEICH_FORMAT',MSwitch_Config_String($key),$s];
   return {};
  }
  if($s=~/\A(?:$num|$rd|$str)\s*(?:===|!==|=>|=<|<>|= =)\s*(?:$num|$rd|$str)\z/){
   push @notes,['FEHLER','VERGLEICH_OPERATOR',MSwitch_Config_String('c1188'),$s];return {};
  }
  if($s=~/\A(?:$num|$rd|$str)\s*(?:==|!=|>=|<=|=|<|>|eq|ne)\z/){
   push @notes,['FEHLER','BEDINGUNG_OPERAND',MSwitch_Config_String('c1189'),$s] unless $s=~/\A\[.+:d\]\s*(?:==|!=|>=|<=|<|>)\z/;return {};
  }
  if($s=~/\A($rd|$num)\s*(==|!=|>=|<=|>|<)\s*($num)\z/){
   my ($a,$o,$b)=($1,$2,0+$3);
   return {rd=>$a,type=>'n',op=>$o,value=>$b,raw=>$s} if $a=~/^\[/;
   return {truth=>$cmp->($a,$o,$b)?1:0,why=>$s};
  }
  if($s=~/\A($rd|$str)\s*(eq|ne)\s*($str)\z/){
   my ($a,$o,$b)=($1,$2,substr($3,1,-1));
   return {rd=>$a,type=>'s',op=>$o eq 'eq'?'==':'!=',value=>$b,raw=>$s} if $a=~/^\[/;
   return {truth=>((substr($a,1,-1) eq $b)==($o eq 'eq'))?1:0,why=>$s};
  }
  return;
 };
 my $v=$walk->($x,0);undef $walk;
 return [] unless $v;
 if(defined $v->{truth}){push @notes,[$v->{truth}?'WARNUNG':'FEHLER',$v->{truth}?'BEDINGUNG_IMMER_WAHR':'BEDINGUNG_IMMER_FALSCH',$v->{truth}?MSwitch_Config_String('c989'):MSwitch_Config_String('c990'),$v->{why}]}
 return \@notes;
};
my $parseFresh=sub {
    my ($kind,$x)=@_;
    return if !defined($x)||ref($x)||length($x)>180;
    if($kind eq 'testliteral'){
        $x=$unquote->($x);
        return ['1 == 1'] if $x=~/\A[ \t]*1[ \t]*={1,2}[ \t]*1[ \t]*\z/;
        return ['"eins" eq "eins"'] if $x eq '"eins" eq "eins"';
        return;
    }
    if($kind eq 'condition'){$x=$unquote->($x)}
    if($kind eq 'condition' && $x=~/\A(\(?) *\[($atom):($atom)(:d)?\] *(=|==|!=|eq|ne|>=|<=|<|>) *("[\w.-]{1,40}"|-?\d{1,8}(?:\.\d{1,6})?) *(\)?)\z/a){
        my @p=($1,$2,$3,$4//'',$5,$6,$7);
        return if $p[2]=~/^(?:EVT|EVENT|password|token|secret)/i || $p[1]=~/^(?:MSwitch_Self|Snippet|RAW)$/;
        return \@p;
    }
    if($kind eq 'delay' && $x=~/\A(\d{1,2}):(\d{1,2}):(\d{1,2})\z/a && $2<60 && $3<60){return [$1,$2,$3]}
    return [$x] if $kind=~/\A(?:command|argument)\z/ && $x=~/\A$atom\z/ && $x!~/password|token|secret|api_key/i;
    return;
};
my $parse=sub {
    my ($kind,$x)=@_;
    return $parseFresh->(@_) unless $mswBatchStepCache && $kind eq 'condition' && defined($x) && !ref($x) && length($x)<=180;
    my $memo=($mswBatchStepCache->{conditions}//={});
    return $parseFresh->(@_) if keys(%$memo)>=256;
    $memo->{$x}=scalar $parseFresh->(@_) unless exists $memo->{$x};
    return unless $memo->{$x};
    return [@{$memo->{$x}}];
};
my $render=sub {
    my ($k,$v)=@_;
    return "$v->[0]\[$v->[1]:$v->[2]$v->[3]\] $v->[4] $v->[5]$v->[6]" if $k eq 'condition';
    return join(':',@$v);
};
my $ops=sub {
    my ($k,$p,$q)=@_;
    return unless $p && $q && @$p==@$q;
    if($k eq 'testliteral'){
        return unless @$p==1 && $p->[0] eq '1 == 1' && $q->[0] eq '"eins" eq "eins"';
        return [[0,$p->[0],$q->[0]]];
    }
    my @steps;
    for my $i(0..$#$p){
        next if $p->[$i] eq $q->[$i];
        if($k eq 'delay'){
            return unless length($p->[$i])==1 && $q->[$i] eq '0'.$p->[$i];
            push @steps,[$i,'pad',''];
        }else{
            return if $k eq 'condition' && ($i==3||$i==5||($i==4 && !($p->[4] eq '=' && $q->[4] eq ($p->[5]=~/^"/?'eq':'=='))));
            push @steps,[$i,$p->[$i],$q->[$i]];
        }
    }
    return unless @steps && @steps<=4;
    return \@steps;
};
my $rewrite=sub {
    my ($k,$p,$steps)=@_;
    return unless $p;
    my @q=@$p;
    for my $op(@$steps){
        my ($i,$from,$to)=@$op;
        if($k eq 'delay'){return unless length($q[$i])==1;$q[$i]='0'.$q[$i]}
        else{return unless $q[$i] eq $from;$q[$i]=$to}
    }
    return if $k eq 'condition' && (length($q[0])!=length($q[6])||$q[4] eq '='||($q[5]=~/^"/ ? $q[4]!~/^(eq|ne)$/ : $q[4]=~/^(eq|ne)$/));
    return if $k eq 'delay' && grep {length($_)!=2} @q;
    return $render->($k,\@q);
};
my $rank=sub {
    my ($e)=@_;
    my $count=scalar keys %{$e->{proof}};
    my $variety=scalar keys %{{map {$_=>1} values %{$e->{proof}}}};
    my $v=25+20*$count+10*$variety+5*$e->{accepted}+10*$e->{checked}-20*$e->{rejected}-30*$e->{returned}-25*$e->{errors};
    return $count<2 ? 40 : $v<0?0:$v>99?99:$v;
};
my $aKey=sub {substr($diagHash->(join "\0",@_),0,24)};
my $json=sub {JSON::PP->new->canonical->ascii->encode($_[0])};
my $aid=sub {my $e=shift;return 'R_'.$aKey->($e->{field},$e->{scope},$json->($e->{steps}),$e->{code})};
# Markierte Testregeln haben feste, getrennte Identitaeten.
my $literalScope=$aKey->('TESTREGEL_BEDINGUNG_1');
my $perlDemoScope=substr($diagHash->('TESTREGEL_DEMO_PERL'),0,24);
# Development permission is fail-closed and independent of saved readings.
my ($devGate,$devEngine,$devControl,$devBundle);
our ($mswDevForcedDeny,$mswDevForcedMissing); # Regression can only deny, never grant.
my $devPath=sub {
    require File::Spec;
    my $p=File::Spec->rel2abs(__FILE__);$p=~s/MSwitch_Diag8[.]pm\z/$_[0]/ or die 'path';
    return $p;
};
# Neue beschränkbare Funktionen hier mit eigener Sprach-ID und Zugriffskontrolle registrieren.
my @features=([support=>1130],[live=>1131],[viewer=>1132],[import=>1133],[perl=>1134],[demo=>1135]);
my %knownFeature=map {$_->[0]=>1} @features;
# MSW_RELEASE_TEMP: nur lokale, mit dem Modul-Update ausgelieferte Statusdatei.
my $featureFile=sub {$devPath->('MSwitch_Features.json')};
my $featureRead=sub {
 my $file=$featureFile->();
 return {} unless -e $file;
 die 'invalid' if -l $file || !-f $file || -s $file>16384;
 open my $fh,'<:raw',$file or die 'read';local $/;require JSON;
 my $cfg=JSON::decode_json(<$fh>);close $fh;
 die 'invalid' unless ref($cfg) eq 'HASH' && defined($cfg->{schema}) && !ref($cfg->{schema}) && $cfg->{schema} eq '1' && ref($cfg->{features}) eq 'HASH';
 for(values %{$cfg->{features}}){die 'invalid' unless defined && !ref && /\A(?:dev|public)\z/}
 my %flags;
 for my $key(keys %knownFeature){$flags{$key}=($cfg->{features}{$key}//'dev') eq 'public'?'local':'dev'}
 return \%flags;
};
# Nur optionale Zugriffe: get/set, Diagnose und Lernen. Keine Timer oder Abfragen im Notify-Pfad.
# Metadaten erkennen Austausch, Aenderung und Loeschung. Inhalt nur bei Bedarf lesen.
my $fileStamp=sub {
 my $path=shift;
 require Time::HiRes;
 my @s=Time::HiRes::lstat($path);
 return '' unless @s;
 return join(':',@s[0,1,2,7,9,10]);
};
my ($featureFlags,$featureStamp);
my $featureMode=sub {
 my $key=shift;
 my $stamp=$fileStamp->($featureFile->());
 if(!defined($featureStamp) || $stamp ne $featureStamp){
  $featureFlags=eval {$featureRead->()}||{};
  $featureStamp=$stamp;
 }
 return $featureFlags->{$key}//'dev';
};
my $hardwareOK=sub {
 return 0 if $mswDevForcedDeny || $mswDevForcedMissing;
 $devGate=eval {main::MSwitch_ReleaseHardware($devPath->('MSwitch_DevHardware.pm'))}?1:0;
 return $devGate;
};
# MSW_RELEASE_TEMP BEGIN private Erweiterung
my ($publisher,@privateCatalog);
my $isOwner=sub {
 my $hw=@_?shift:$hardwareOK->();
 return 0 unless $hw;
 unless(defined $publisher){
  $publisher=eval {my $p=$devPath->('MSwitch_LocalPublisher.pm'); -f $p && !-l $p ? do $p : undef} || {};
  if(ref($publisher) eq 'HASH' && $publisher->{owner}){
   @privateCatalog=@{$publisher->{catalog}||[]};
   $knownFeature{$_}=1 for @privateCatalog;
   undef $featureStamp;
  }
 }
 return (ref($publisher) eq 'HASH' && $publisher->{owner})?1:0;
};
my $draft=File::Spec->catfile(AttrVal('global','modpath','.'),'log','MSwitch_PublisherDraft.json');
# MSW_RELEASE_TEMP END
my $permitted=sub {
 my ($key,$hw)=@_;
 return 0 if !$knownFeature{$key} || $mswDevForcedDeny || $mswDevForcedMissing;
 return ($hw || $featureMode->($key) eq 'local')?1:0;
};
my $devStatus=sub {
 my $hw=$hardwareOK->();
 my $demo=-f $devPath->('MSwitch_DevLearning.pm') && !-l $devPath->('MSwitch_DevLearning.pm');
 my $perl=$demo && !(grep {!-f $devPath->($_) || -l $devPath->($_)} qw(MSwitch_PerlWorker.pl MSwitch_PerlAsync.pm));
 return {hardware=>$hw,perl=>($perl && $permitted->('perl',$hw))?1:0,demo=>($demo && $permitted->('demo',$hw))?1:0,reason=>$mswDevForcedMissing?'missing':!$hw?'hardware':$perl?'allowed':'missing'};
};
# Kleine Einzelabfrage ohne Aufbau des Verwaltungsmenues oder der Sprachliste.
my $featureAllowed=sub {
 my $key=shift;
 return 0 if $mswDevForcedDeny || $mswDevForcedMissing || !$knownFeature{$key};
 require File::Spec;
 return 0 unless -f File::Spec->catfile(AttrVal('global','modpath','.'),'www','pgm2','MSwitch_Diagnose.js');
 return 1 if $featureMode->($key) eq 'local';
 return $hardwareOK->();
};
my $panelAccess=sub {
 my $hw=$hardwareOK->();
 my $owner=$isOwner->($hw);
 return {manager=>$owner,panelAllowed=>($hw || $featureAllowed->('viewer') || $featureAllowed->('import'))?1:0};
};
my $viewerAccess=sub {
 my $hw=$hardwareOK->();
 my $js=-f File::Spec->catfile(AttrVal('global','modpath','.'),'www','pgm2','MSwitch_Diagnose.js');
 my $out={ok=>1,experimental=>1,manager=>$isOwner->($hw)};
 for my $k(qw(viewer live support import)){
  $out->{$k eq 'viewer'?'allowed':$k.'Allowed'}=$js?$permitted->($k,$hw):0;
  $out->{$k.'Public'}=$featureMode->($k) eq 'local'?1:0;
 }
 $out->{panelAllowed}=($out->{allowed} || $out->{importAllowed} || $hw)?1:0;
 if($out->{manager}){
  my $edit=$publisher->{read}->($draft);
  $out->{catalog}={map {$_=>{mode=>($edit->{$_}//$featureMode->($_)),installedMode=>$featureMode->($_)}} @privateCatalog};
  $out->{features}=[map {+{key=>$_->[0],label=>MSwitch_Config_String('c'.$_->[1]),mode=>($edit->{$_->[0]}// $featureMode->($_->[0])),installedMode=>$featureMode->($_->[0])}} @features];
  $out->{words}=[map {MSwitch_Config_String('c'.$_)} 1136..1145];
 }
 return $out;
};
$api->{FeatureSet}=sub {
 my ($key,$old,$new)=@_;
 return {ok=>0} unless $isOwner->() && $knownFeature{$key} && $old=~/\A(dev|local)\z/ && $new=~/\A(dev|local)\z/ && $old ne $new && !MSwitch_Undo_Blocked();
 return $publisher->{save}->($key,$old,$new,$draft,{map {$_=>$featureMode->($_)} keys %knownFeature});
};
# Supportberichte werden im Browser als kopierbare Definitionen aufbereitet. Kein automatischer Geräteimport.
our $featurelevel;
our %ntfyHash;
my $registration=sub {
 my ($h)=@_;
 my $n=$h->{NAME};
 return unless exists $defs{$n} && $defs{$n}==$h;
 my $src=ReadingsVal($n,'.Trigger_device','');
 return if MSwitch_Trigger_IsEmpty($src);
 my ($status,$why)=eval { MSwitch_Notify_Inspect($h,0) };
 return ('WARNUNG','Status nicht ermittelbar') if $@ || !$status;
 return ('HINWEIS','Manuelle Diagnosepause aktiv. Ereignisempfang vorübergehend abgeschaltet.') if $status eq 'skip' && ($why//'') eq 'pause';
 return ('HINWEIS','Triggerprüfung wegen ausgelöstem Safemode ausgesetzt') if $status eq 'skip' && ($why//'') eq 'safe';
 return ('HINWEIS','ausgenommen (Gerätemodus oder deaktiviert)') if $status eq 'skip';
 return ('FEHLER','NOTIFYDEV weicht von der konfigurierten Quelle ab') if $status eq 'diff';
 return ('WARNUNG',$why) if $status eq 'warn';
 return ('WARNUNG','FHEM-Empfängerliste noch nicht aufgebaut') unless keys %ntfyHash;
 my $spec=$h->{NOTIFYDEV};
 my @sources;
 if ($src ne 'all_events') {
  @sources=($src eq 'MSwitch_Self' ? $n : $src);
  return ('FEHLER','Triggerquelle fehlt in FHEM') unless exists $defs{$sources[0]};
 } elsif (defined $spec) {
  @sources=eval {devspec2array($spec)};
  return ('WARNUNG','Whitelist ohne auflösbare Quelle') if $@ || !@sources;
 } else {
  @sources=keys %ntfyHash;
 }
 my $missing=0;
 for my $s (@sources) {
  my $list=$ntfyHash{$s} // $ntfyHash{'*'} // [];
  ++$missing unless grep {$_ eq $n} @$list;
 }
 return ('FEHLER',"FHEM-Empfänger fehlt in $missing von ".scalar(@sources)." Listen") if $missing;
 return ('OK','NOTIFYDEV und FHEM-Empfängerliste stimmen überein');
};
my $regText=sub {
 my ($level,$msg)=$registration->(@_);
 return 'FHEM-Trigger: '.($level?"$level – $msg":'kein Ereignistrigger konfiguriert');
};
my $supportSnapshot=sub {
 my ($h,$last,$roles,$mask,$t)=@_;
 my $n=$h->{NAME};my @lines;
 my $clean=sub {
  my $v=shift;return '-' unless defined($v)&&!ref($v)&&length($v);
  return '[...]' if $v=~m{(?:https?://|password|passwort|passwd|secret|token|api.?key|authorization|cookie|bearer|[\w.+-]+\@[\w.-]+\.)}i;
  $v=$mask->($v);$v=~s/[\x00-\x1f\x7f]+/ /g;
  return length($v)>180?substr($v,0,177).'...':$v;
 };
 my $row=sub {my ($key,$val)=@_;push @lines,sprintf("%-26s %s",$key,$clean->($val))};
 my $heading=sub {push @lines,'',$t->[$_[0]]};
 $row->($t->[59],TimeNow());
 $row->('Device',$n);$row->('MSwitch',$h->{MSwitch_Modulversion});
 $row->('FHEM Featurelevel',$featurelevel);$row->('Perl',sprintf('%vd',$^V));$row->('OS',$^O);
 $row->('Asset-Build',$data{MSwitch}{assetBuild});
 $heading->(60);
 $row->('Run-ID',$last->{runId});$row->($t->[61],sprintf('%.2f s',$last->{elapsed}//0));
 $row->($t->[62],$last->{runtimeEntries}//0);
 my %count;
 for my $item (@{$last->{findings}||[]}){next unless ref($item) eq 'HASH';$count{$item->{severity}}++}
 $row->($t->[63],$count{FEHLER}//0);$row->($t->[64],$count{WARNUNG}//0);
 $row->($t->[65],$last->{omitted}//0);$row->($t->[66],$last->{fileErrors}//0);
 $heading->(67);
 for my $key(qw(MODEL STATE NOTIFYDEV eventCount MSwitch_Datenstruktur MSwitch_Init MSwitch_Eventsave)){ $row->($key,$h->{$key}) }
 $row->('disable',AttrVal($n,'disable',0));
 $row->('MSwitch_Debug',AttrVal($n,'MSwitch_Debug',0));
 for my $key(qw(MSwitch_Mode MSwitch_Expert MSwitch_Safemode MSwitch_Delete_Delays MSwitch_generate_Events MSwitch_Eventhistory MSwitch_Extensions event-on-change-reading event-on-update-reading)){
  $row->($key,$attr{$n}{$key}) if exists $attr{$n}{$key};
 }
 $heading->(68);
 for my $key(qw(.Trigger_device .Trigger_on .Trigger_off .Trigger_cmd_on .Trigger_cmd_off .Device_Affected)){
  my $x=$h->{READINGS}{$key};$row->($key,$x->{VAL}) if $x;
 }
 $heading->(69);
 for my $key(qw(state EVENT EVTPART1 EVTPART2 EVTPART3 last_device_trigger last_ID last_cmd last_switch Next_Timer)){
  my $x=$h->{READINGS}{$key};next unless $x;
  $row->($key,($x->{TIME}//'-').' | '.$clean->($x->{VAL}));
 }
 $heading->(70);
 $row->($t->[71],scalar keys %$roles);
 for my $d(sort keys %$roles){
  my $obj=$defs{$d};$row->($d,$obj?join(' | ',$obj->{TYPE}//'-','disable='.AttrVal($d,'disable',0),'state='.$clean->(ReadingsVal($d,'state','-')),ReadingsTimestamp($d,'state','-')):$t->[72]);
 }
 return join("\n",@lines);
};
$api->{Support}=sub {
 my ($h,$run,$seconds)=@_;my $n=$h->{NAME};
 return {ok=>0} unless $featureAllowed->('support') && $n ne 'MSwitch_Config' && $n=~/\A[a-zA-Z0-9._-]+\z/;
 my @t=map {MSwitch_Config_String('c'.$_)} 1050..1101;
 push @t,map {MSwitch_Config_String('c'.$_)} 1103..1108,1110..1125,1150..1165;
 # Die Kennzeichnung bleibt unabhängig von der aktuellen Freigabe sichtbar.
 $t[51]=MSwitch_Config_String('c960');
 if ($run eq 'info') {
  $t[4]=$regText->($h).". ".$t[4];
  return {ok=>1,labels=>\@t};
 }
 if($run eq 'start'){
  $seconds=101 unless defined $seconds; # kompatibel zu älteren Browserseiten
  return {device=>$n,status=>'error',error=>$t[76]} unless !ref($seconds) && $seconds=~/\A[0-9]{3,4}\z/ && $seconds>=100 && $seconds<=3600;
  return {device=>$n,status=>'error',error=>$t[9]} if MSwitch_Diag_OnceLocked();
  return MSwitch_Diag_OnceStart($h,0,0+$seconds,0,1);
 }
 if($run eq 'finish'){
  my $active=$MSwitch_Diag_OnceRun;
  # Only the authorized, matching support observation may be ended early.
  return MSwitch_Diag_OnceStatus($n,$seconds) if !$active && defined($seconds) && $MSwitch_Diag_OnceLast && $MSwitch_Diag_OnceLast->{device} eq $n && $MSwitch_Diag_OnceLast->{runId} eq $seconds && $MSwitch_Diag_OnceLast->{supportOK};
  return {device=>$n,status=>'error',error=>$t[13]} unless defined($seconds) && $active && $active->{support} && !$active->{batch} && !$active->{finishing} && !$active->{abort} && $active->{device} eq $n && $active->{id} eq $seconds && $active->{phase} eq 'observe' && $active->{observeStarted} && $active->{supportTriggerCount};
  $active->{manual}=1;
  $active->{supportFinishedEarly}=1;
  MSwitch_Diag_OnceFinish($active->{token});
  return MSwitch_Diag_OnceStatus($n,$seconds);
 }
 my $last=$MSwitch_Diag_OnceLast;
 return {ok=>0,error=>$t[13]} unless !$MSwitch_Diag_OnceRun && $last && $last->{device} eq $n && $last->{runId} eq $run && $last->{status} eq 'done' && $last->{supportOK} && length($last->{report}//'');
 my ($r,$a,$sig)=MSwitch_Diag_ConfigSnapshot($h);
 return {ok=>0,error=>$t[14]} unless $last->{supportSig} eq $diagHash->($sig) && $r->{'.V_Check'} eq 'V6.3';
 my $prefix='UT_'.substr($diagHash->($run),0,8).'_';
 my $copy=$prefix.$n;
 my $mask=sub {
  my $s=MSwitch_UI_MaskCsrf(shift//'');
  $s=~s{(https?://)[^/\s@]+@}{$1***@}ig;
  $s=~s{((?:password|passwd|passwort|api[_-]?key|access[_-]?token|token|secret|authorization|cookie|bearer)\b["']?\s*[:= ]+\s*["']?)[^\r\n]*}{$1***}ig;
  return $s;
 };
 my (%roles,%cmd,%rd,%groups,%warnings);
 my $literal=qr/[A-Za-z0-9_.-]+/;
 for(split /\r?\n/,$a->{MSwitch_Device_Groups}//''){
  if(/^\s*($literal)\s*->\s*(.+)$/){$groups{$1}=[split /\s*,\s*/,$2]}
 }
 my $add=sub {
  my ($d,$role,$c,$reading)=@_;
  return if !defined $d || $d eq $n || $d=~/\A(?:no_device|no_trigger|undef|FreeCmd|MSwitch_Self|Snippet|RAW|MSwitch_Config)\z/;
  if($d eq 'all_events'||$d!~/\A$literal\z/){$warnings{$t[15]}=1;return}
  my @todo=($d);my %seen;
  while(@todo){
   my $x=shift @todo;next if $seen{$x}++ || $x eq $n;
   if($groups{$x}){push @todo,@{$groups{$x}};next}
   if($x!~/\A$literal\z/){$warnings{$t[15]}=1;next}
   $roles{$x}{$role}=1;
   $cmd{$x}{$c}=1 if defined($c) && $c=~/\A$literal\z/ && $c ne 'no_action';
   $rd{$x}{$reading}=1 if defined($reading) && $reading=~/\A$literal\z/;
  }
 };
 my $trigger=$r->{'.Trigger_device'};
 for(split /[,\s]+/,$trigger){$add->($_,$t[16]) if length && /\S/}
 for(split /[,\s]+/,$r->{'.Trigger_Whitelist'}){$add->($_,$t[16]) if exists $defs{$_}}
 my %plain=%$r;
 for my $k(qw(.Trigger_condition .Device_Affected_Details_new)){
  $plain{$k}=MSwitch_Asc($r->{$k}) if length $r->{$k};
 }
 my $details=$plain{'.Device_Affected_Details_new'};
 for my $row(split /#\[ND\]/,$details){
  my @f=split /#\[NF\]/,$row,-1;next unless @f>=19;
  my ($d)=$f[0]=~/^(.+)-AbsCmd\d+$/;next unless $d;
  for my $i(1,2){$add->($d,$t[17],$f[$i])}
  $warnings{$t[15]}=1 if $d eq 'FreeCmd';
 }
 for my $d(split /,/,$r->{'.Device_Affected'}){$d=~s/-AbsCmd\d+$//;$add->($d,$t[17])}
 for my $s(values %plain,values %$a){
  my $x=$unquote->($s//'');
  $warnings{$t[15]}=1 if $x=~/[{}]|\$SELF|all_events/;
  while($x=~/\[($literal):($literal)(?=[:\]])/g){my ($d,$k)=($1,$2);next if $d=~/^\d+$/;$add->($d,$t[18],undef,$k)}
  while($x=~/\b(set|setreading|trigger|get)\s+($literal)\s+($literal)/g){my ($op,$d,$c)=($1,$2,$3);$add->($d,$t[17],$op eq 'set'?$c:undef,$op eq 'setreading'?$c:undef)}
  while($x=~/\bReadings(?:Val|Num|Timestamp)\s*\(\s*['"]($literal)['"]\s*,\s*['"]($literal)['"]/g){$add->($1,$t[18],undef,$2)}
 }
 for my $k(qw(.Trigger_on .Trigger_off .Trigger_cmd_on .Trigger_cmd_off)){
  my $x=$unquote->($r->{$k});while($x=~/(?:^|[,\s])($literal):($literal):/g){my ($d,$key)=($1,$2);$add->($d,$t[16],undef,$key) if exists $defs{$d}}
 }
 if($trigger eq 'all_events'){
  while($last->{report}=~/Event empfangen:\s*($literal):($literal):/g){my ($d,$key)=($1,$2);$add->($d,$t[16],undef,$key) if exists $defs{$d}}
 }
 return {ok=>0,error=>$t[30]} if keys(%roles)>150;
 my %map=map {$_=>$prefix.$_} ($n,keys %roles);
 my $rename=sub {
  my ($s,$key)=@_;
  if($key=~/^(?:\.Trigger_device|\.Trigger_Whitelist|MSwitch_Device_Groups)$/){ $s=~s{(?<![A-Za-z0-9_.-])([A-Za-z0-9_.-]+?)(?=-AbsCmd\d+\b|[:\],\s'"]|#\[(?:sp|dp|NF|ND)\]|$)}{$map{$1}//$1}ge;return $s}
  $s=~s{(?<![A-Za-z0-9_.-])([A-Za-z0-9_.-]+)(?=-AbsCmd\d+\b)}{$map{$1}//$1}ge;
  $s=~s{(\[|\b(?:set|setreading|trigger|get)(?:\s+|#\[sp\])|Readings(?:Val|Num|Timestamp)\s*\(\s*['"])([A-Za-z0-9_.-]+)(?=:|#\[dp\]|\s|#\[sp\]|['"])}{$1.($map{$2}//$2)}ge;
  if($key=~/^\.Trigger_/){$s=~s{(^|[,\s])([A-Za-z0-9_.-]+)(?=:|#\[dp\])}{$1.($map{$2}//$2)}ge}
  return $s;
 };
 my (@blocks,@index);
 for my $d(sort keys %roles){
  my $u=$map{$d};my $obj=$defs{$d};my $type=$obj?$obj->{TYPE}:'?';
  push @index,"$d ($type) -> $u  |  ".join(', ',sort keys %{$roles{$d}});
  my %c=%{$cmd{$d}||{}};my %read=%{$rd{$d}||{}};
  for(split /\s+/,AttrVal($d,'setList','')){ $c{$1}=1 if /^($literal)(?::|$)/ }
  for(split /\s+/,AttrVal($d,'readingList','')){ $read{$_}=1 if /\A$literal\z/ }
  $read{state}=1;
  for my $k(keys %c){$read{$k}=1 if exists($defs{$d}) && exists($defs{$d}{READINGS}{$k})}
  my @lines=("define $u dummy","attr $u room 00_Usertest");
  my @rl=sort grep {$_ ne 'state' && !/password|secret|token|passwort|api.?key/i} keys %read;
  $c{$_}=1 for @rl;
  $c{on}=$c{off}=1 if $roles{$d}{$t[16]} || !keys(%c);
  push @lines,"attr $u setList ".join(' ',sort keys %c);
  push @lines,"attr $u readingList ".join(' ',@rl) if @rl;
  for my $k ('state',@rl){
   my $val=$obj?ReadingsVal($d,$k,''):'';
   next unless length($val);
   if($val=~/\A[a-zA-Z0-9_.:+% -]{1,60}\z/ && $mask->($val) eq $val){push @lines,"setreading $u $k $val"}
   else{$warnings{$t[31]}=1}
  }
  push @blocks,{file=>"$u.cfg",text=>join("\n",@lines)};
 }
 my $raw=MSwitch_Asc(MSwitch_Backup_SaveDevice($h,'support'));
 my @lines=("#T -> Einzelrestore","#N -> $copy","#A disable -> 1","#A room -> 00_Usertest");
 for my $line(split /\r?\n/,$raw){
  next unless $line=~/^#([SA]) ([\w.-]+) -> (.*)$/;
  my ($kind,$key,$val)=($1,$2,$3);
  next if $kind eq 'A' && $key!~/\A(?:MSwitch_\w+|setList|readingList|disabledForIntervals)\z/;
  next if $kind eq 'S' && $key!~/\A\.(?:V_Check|Trigger_\w+|Device_Affected(?:_Details_new)?|Distributor|First_init|sysconf)\z/;
  next if $key=~/\A(?:MSwitch_INIT|MSwitch_Debug|\.Trigger_log|\.sysconf)\z/;
  if($mask->($val) ne $val || $key=~/password|token|secret|api.?key/i){return {ok=>0,error=>$t[32]}}
  $val=$rename->($val,$key) if $key ne '.V_Check';
  push @lines,"#$kind $key -> $val";
 }
 my $text=join("\n",@lines)."\n";
 utf8::encode($text) if utf8::is_utf8($text);my $hex=MSwitch_Hex($text);my $err=MSwitch_Structure_Error($hex,0);
 return {ok=>0,error=>$err} if $err;
 push @blocks,{file=>"$copy.cfg",text=>"define $copy MSwitch HEX $hex\nattr $copy room 00_Usertest\nattr $copy disable 1"};
 return {ok=>1,device=>$n,version=>$h->{MSwitch_Modulversion},run=>$run,events=>$last->{runtimeEntries},copy=>$copy." disable",config=>$text,snapshot=>$regText->($h)."\n".$supportSnapshot->($h,$last,\%roles,$mask,\@t),report=>$mask->($last->{report}),index=>\@index,blocks=>\@blocks,warnings=>[sort keys %warnings]};
};

$api->{ViewerAllowed}=sub {return $panelAccess->()->{panelAllowed}};
$api->{FeatureManager}=sub {return $isOwner->()};
$api->{FeaturePanel}=sub {return $panelAccess->()};
$api->{ViewerAccess}=sub {return MSwitch_UI_JSON($viewerAccess->())};
my $literalEntry=sub {
    my $db=shift;
    return unless $devStatus->()->{demo};
    return if ($db->{memory}{condition}||{})->{disabled};
    for my $id(keys %{$db->{patterns}||{}}){
        my $e=$db->{patterns}{$id};
        return ($id,$e) if ($e->{testLabel}//'') eq 'TESTREGEL_BEDINGUNG_1' && $e->{field} eq 'testliteral' && $e->{scope} eq $literalScope && !$e->{disabled};
    }
    return;
};
my $checkAdaptive=sub {
    my ($db)=@_;
    my $all=$db->{patterns}||={};
    die 'patterns' unless ref($all) eq 'HASH' && keys(%$all)<=48;
    for my $id(keys %$all){
        my $e=$all->{$id};
        die 'id' unless $id eq $aid->($e) && $e->{scope}=~/\A[a-f0-9]{24}\z/ && $e->{code}=~/\A[A-Z_]{3,32}\z/;
        my $k=$e->{field};
        if($k eq 'testliteral'){
            die 'test rule' unless ($e->{testLabel}//'') eq 'TESTREGEL_BEDINGUNG_1' && $e->{scope} eq $literalScope && $e->{code} eq 'TESTREGEL_BEDINGUNG';
        }
        my ($p,$q)=map {scalar $parse->($k,$_)} @$e{qw(input output)};
        my $steps=$ops->($k,$p,$q);
        die 'steps' unless $steps && $json->($steps) eq $json->($e->{steps}) && ($rewrite->($k,$p,$steps)//'') eq $e->{output};
        die 'proof' unless ref($e->{proof}) eq 'HASH' && keys(%{$e->{proof}})<=6;
        for(qw(disabled accepted rejected returned errors checked)){die 'counter' unless ($e->{$_}//0)=~/\A[0-9]{1,8}\z/;$e->{$_}//=0}
    }
    die 'samples' if keys(%{$db->{samples}||{}})>128;
};
# Neu: Klassifikation ohne Ausführung von Device-Befehlen.
my $classify=sub {
    my ($k,$p,$dev,$cmd)=@_;
    my $type=$defs{$dev} ? $defs{$dev}{TYPE}//'' : '';
    if($k eq 'condition'){
        my ($l,$d,$rd,$mod,$op,$v,$r)=@$p;
        my $obj=$defs{$d};
        my $code=!$obj?'DEVICE_FEHLT':!exists(($obj->{READINGS}||{})->{$rd})?'READING_FEHLT':$op eq '='?'VERGLEICH_FORMAT':length($l)!=length($r)?'BEDINGUNG_KLAMMERN':'';
        return ($code,$aKey->($k,$obj?($obj->{TYPE}//''):$d,$mod,$v=~/^"/?'text':'num',$op,$l,$r));
    }
    if($k eq 'delay'){return ((grep {length($_)<2} @$p)?'DELAY_FORMAT':'',$aKey->($k,map {length} @$p))}
    return ('skip','') unless $type eq 'dummy';
    my $spec=AttrVal($dev,'setList','');
    my %set=map {my ($x,$y)=split /:/,$_,2;($x=>$y//'')} split /\s+/,$spec;
    return ('skip','') if !%set || exists $set{state} || exists $set{'*'} || !grep {length} values %set;
    my @ok=keys %set;
    if($k eq 'argument'){
        return ('skip','') unless ($set{$cmd}//'')=~/\A$atom(?:,$atom)+\z/;
        @ok=split /,/,$set{$cmd};
    }
    my $prefix=uc($k);
    return ((grep {$_ eq $p->[0]} @ok)?'':(grep {lc($_) eq lc($p->[0])} @ok)?$prefix.'_CASE':$prefix.'_UNKNOWN',$aKey->($k,$type,$spec,$k eq 'argument'?$cmd:''));
};
my $fields=sub {
    my ($h,$r,$fn,$testConditions)=@_;
    my $hex=$r->{'.Device_Affected_Details_new'}//'';
    return unless length($hex)<=524288 && $hex=~/\A(?:[a-f0-9]{2})+\z/;
    my @rows=split /#\[ND\]/,pack('H*',$hex),-1;
    my %listed; $listed{$_}++ for split /,/,($r->{'.Device_Affected'}//'');
    my %count;for(@rows){my ($b)=split /#\[NF\]/; $count{$b}++ if defined $b}
    for my $i(0..$#rows){
        my @f=split /#\[NF\]/,$rows[$i],-1;
        next unless @f>=19 && @f<=23 && $f[0]=~/\A($atom)-AbsCmd\d+\z/ && $f[14]=~/^\d+$/ && ($listed{$f[0]}//0)==1 && $count{$f[0]}==1;
        my ($dev)=$f[0]=~/^(.+)-AbsCmd/;
        next if $dev eq 'FreeCmd' && !$testConditions;
        for my $c(1,2){
            next if !$f[$c] || $f[$c] eq 'no_action';
            for my $pair(['condition',8],['command',0],['argument',2],['delay',6]){
                my ($k,$off)=@$pair;my $j=$off+$c;
                next if $dev eq 'FreeCmd' && $k ne 'condition';
                next if $k eq 'delay' && $f[4+$c]!~/^delay[012]$/;
                my $p=$parse->($k,$f[$j]) or next;
                my ($code,$scope)=$classify->($k,$p,$dev,$f[$c]);
                next if $code eq 'skip';
                $fn->($k,$p,$code,$scope,$dev,\@f,$i,$j,$c,\@rows);
            }
        }
    }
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
    $empty->{patterns}=$old->{patterns}||{};
    $empty->{lastRuleNumber}=$old->{lastRuleNumber}//100000;
    $assignNumbers->($empty);
    $empty->{delayHistory}=$old->{delayHistory}||{};
    $empty->{samples}=$old->{samples}||{};
    $checkAdaptive->($empty);
    $empty->{memory}=$cleanMemory->($old->{memory}||{});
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
            my $info=$x->{info};
            $info=undef unless ref($info) eq 'HASH' && ($info->{input}//'')=~/\A[0-9.,: ]{1,32}\z/ && ($info->{output}//'')=~/\A[0-9.:]{1,32}\z/;
            push @items,{info=>$info,rule=>$x->{rule},after=>$x->{after},example=>$x->{example},findings=>$x->{findings}};
            last if @items>=12;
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
    $assignNumbers->($store);
    $checkAdaptive->($store);
    my $payload=JSON::PP->new->canonical->utf8->max_depth(10)->encode($store);
    if(length($payload)>131072){
        my @stale=sort {$store->{samples}{$a}{at}<=>$store->{samples}{$b}{at}} keys %{$store->{samples}||{}};
        while(length($payload)>131072 && (@stale||@keys)){
            if(@stale){delete $store->{samples}{shift @stale}}
            else{delete $store->{pending}{pop @keys}}
            $payload=JSON::PP->new->canonical->utf8->max_depth(10)->encode($store);
        }
    }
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
# Neu: Persistente Rückmeldungen. Kein Code und keine Eventwerte werden importiert.
my $storeNow=sub {
    return {rules=>{},pending=>{},memory=>{},patterns=>{}} unless $learningOn->();
    return $mswRepairStore if $mswRepairStore;
    return eval {$ruleRead->($rulePath->())} || {rules=>{},pending=>{},memory=>{}};
};
my $boundedPair=sub {
    my ($map,$key,$value)=@_;
    delete $map->{(sort keys %$map)[0]} if keys(%$map)>=16 && !exists $map->{$key};
    $map->{$key}=$value;
};

# Neu: optionaler Perl-Lernmodus. Nur die geprüfte Generatorbibliothek einbinden.
my $perlEngine;
my $getDevBundle=sub {
    die 'developer locked' unless $devStatus->()->{demo} || $devStatus->()->{perl};
    unless($devBundle){
        my $lib=do $devPath->('MSwitch_DevLearning.pm');
        die ($@||$!||'developer learning package') unless ref($lib) eq 'HASH'
            && ref($lib->{compiler}) eq 'HASH' && ref($lib->{intel}) eq 'HASH'
            && ref($lib->{controller}) eq 'CODE' && ref($lib->{demo}) eq 'CODE';
        $devBundle=$lib;
    }
    return $devBundle;
};
my $perlMode=sub {
    return 0 if !$learningOn->() || $mswIsolatedLearningTest || !$devStatus->()->{perl};
    return main::MSwitch_C2Learning("perl",'off') eq 'on';
};
my $getPerlEngine=sub {
    die 'developer locked' unless $devStatus->()->{perl};
    unless($perlEngine){
        require File::Spec;
        my $lib=$getDevBundle->()->{compiler};
        die 'engine' unless ref($lib) eq 'HASH' && ref($lib->{build}) eq 'CODE' && ref($lib->{verify}) eq 'CODE';
        $perlEngine=$lib;
    }
    return $perlEngine;
};
my $compileRule=sub {
    my ($id,$e)=@_;
    return unless $perlMode->() && $e && $e->{field} ne 'testliteral' && !$e->{disabled} && $rank->($e)>=75 && @{$e->{history}||[]}>=2;
    my $job=eval {
        $getPerlEngine->();
        $perlEngine->{build}->($id,$e,$parse,$ops,$json,$diagHash);
    };
    return $job;
};
my ($dispatcher,$inChild);
my $queue=sub {
    return $dispatcher if $dispatcher;
    require File::Spec;
    my $path=$devPath->('MSwitch_PerlAsync.pm');
    my $q=do $path;
    die ($@||'queue') unless ref($q) eq 'HASH';
    return $dispatcher=$q;
};
my $submit=sub {
    my ($work,$done,$ui,$limit)=@_;
    my $q=$queue->();
    my $id=$q->{add}->(sub {$inChild=1;return scalar $work->()},$done,$ui,$limit);
    return $ui?$q->{poll}->($id):$id;
};
my $reviewRule=sub {
    my ($id,$e,$job,$result)=@_;
    my $was=$e->{perlCheck}||{};
    die 'no result' unless $result;
    my $active=$result->{ok} && ($was->{digest}//'') eq $job->{digest} && $was->{active};
    $e->{perlCheck}={digest=>$job->{digest},active=>$active?1:0,ok=>$result->{ok},
        passed=>$result->{passed},total=>$result->{total},at=>time};
    return $result;
};
my $testNewRule=sub {
    my ($id,$e)=@_;
    return unless $perlMode->();
    my $job=$compileRule->($id,$e) or return;
    if($inChild){return $reviewRule->($id,$e,$job,$perlEngine->{verify}->($job,$json))}
    my $file=$rulePath->();
    my $stamp=$json->($e->{perlCheck}||{});
    my $auto=$submit->(sub {$perlEngine->{verify}->($job,$json)},sub {
        my ($out,$err)=@_;
        if($err){Log3('MSwitch_Config',2,"Perl $id: $err");return}
        my $db=$ruleRead->($file);
        my $now=$db->{patterns}{$id} or return;
        return if ($db->{memory}{$now->{field}}||{})->{disabled} || $json->($now->{perlCheck}||{}) ne $stamp;
        my $fresh=$compileRule->($id,$now) or return;
        return unless $fresh->{digest} eq $job->{digest};
        $reviewRule->($id,$now,$fresh,$out);
        $ruleWrite->($file,$db);
    });
    push @{$MSwitch_Diag_OnceRun->{perlAuto}},$auto if $MSwitch_Diag_OnceRun;
};
my $proofValue=sub {
    my ($job,$field,$p,$wanted,$device)=@_;
    return unless $perlMode->();
    $getPerlEngine->();
    # Retain only bounded fingerprints, never raw values or executable code.
    my $test;
    if($inChild){$test=$perlEngine->{verify}->($job,$json,$p)}
    else {
        my $key=$diagHash->($json->([$device,$job->{digest},$p,$wanted]));
        my $cache=$data{MSwitch}{'.perlProofs'}||={};
        my $r=$MSwitch_Diag_OnceRun;
        if(!$r || $r->{finishing} || ($r->{phase}//'')!~/^(setup|batch)$/ || exists $r->{perlTasks}{$key}){
            return $cache->{$key}?$wanted:undef;
        }
        delete $cache->{$key};
        $r->{perlTasks}{$key}=$submit->(sub {$perlEngine->{verify}->($job,$json,$p)},sub {
            my ($res,$err)=@_;
            $r->{perlTasks}{$key}='';
            return unless $MSwitch_Diag_OnceRun && $MSwitch_Diag_OnceRun==$r && !$r->{finishing};
            return unless $res && $res->{ok} && ref($res->{actual}) eq 'ARRAY' && @{$res->{actual}}==@$p;
            return unless $render->($field,$res->{actual}) eq $wanted;
            delete $cache->{(keys %$cache)[0]} if keys(%$cache)>=512;
            $cache->{$key}=1;
        });
        return;
    }
    return unless $test->{ok} && ref($test->{actual}) eq 'ARRAY' && @{$test->{actual}}==@$p;
    my $value=$render->($field,$test->{actual});
    return unless $wanted eq $value;
    return $value;
};
my $externalValue=sub {
    my ($id,$e,$p,$wanted,$device)=@_;
    my $state=$e->{perlCheck}||{};
    return unless $state->{active} && $state->{ok};
    my $job=$compileRule->($id,$e) or return;
    return unless $job->{digest} eq ($state->{digest}//'');
    return $proofValue->($job,$e->{field},$p,$wanted,$device);
};



# Separate optional synthesis and data registry. Only invoked by diagnosis/management.
my $getIntel=sub {
    die 'developer locked' unless $devStatus->()->{perl};
    unless($devEngine){
        $devEngine=$getDevBundle->()->{intel};
        die ($@||'intelligence') unless ref($devEngine) eq 'HASH';
    }
    return $devEngine;
};
my $intelPath=sub {
    return "$mswLearningLabPath.intelligence".($_[0]?'.demo':'').'.json' if $mswLearningLabPath;
    return File::Spec->catfile(AttrVal('global','modpath','.'),'log','MSwitch_PerlIntelligence'.($_[0]?'_Demo':'').'.json');
};
my $intelContext=sub {
    my ($device,$reading)=@_;
    return unless $defs{$device} && exists(($defs{$device}{READINGS}||{})->{$reading});
    return $defs{$device}{TYPE};
};
my $intelManage=sub {
    my ($demo,$action,$token)=@_;
    my $permit=sub {my $isDemo=shift;return $isDemo?($devStatus->()->{demo} && $devStatus->()->{perl} && $learningOn->()):$perlMode->()};
    die 'developer locked' unless $permit->($demo);
    my $engine=$getIntel->();
    unless($devControl){
        my $factory=$getDevBundle->()->{controller};
        die ($@||'controller') unless ref($factory) eq 'CODE';
        $devControl=$factory->($engine,sub {$getPerlEngine->()->{verify}->($_[0],$json)},$submit,$parse,$intelContext,$ruleRead,$rulePath,$intelPath,$permit,$json,
            sub {MSwitch_Diag_OnceLocked() || MSwitch_Ext_Active('test') || ($data{MSwitch}{runningbackup}//'') eq 'ja'});
    }
    return $devControl->($demo,$action,$token);
};
my $intelPlans=sub {
    my ($db,$h,$r,$list)=@_;
    return unless $perlMode->();
    my $engine=eval {$getIntel->()} or return;
    my $d=eval {$engine->{read}->($intelPath->(0))} or return;
    my @rules;
    for my $e(values %{$d->{rules}}){
        next unless $e->{stage} eq 'approved' && ($e->{test}||{})->{ok} && $engine->{eligible}->($db,$e);
        next if $e->{testLabel} && !$devStatus->()->{demo};
        my $job=eval {$engine->{build}->($e,$parse)} or next;
        next unless $job->{digest} eq ($e->{test}{digest}//'');
        push @rules,[$e,$job];
    }
    return unless @rules;
    $fields->($h,$r,sub {
        my ($k,$p,$code,$scope,$dev,$f,$i,$j,$c)=@_;
        return unless ($k eq 'condition' && $code eq 'VERGLEICH_FORMAT') || ($k eq 'delay' && $code eq 'DELAY_FORMAT');
        for my $pair(@rules){
            my ($e,$job)=@$pair;
            next unless $e->{spec}{family} eq ($k eq 'condition'?'comparison':'duration');
            my $ctx=$k eq 'condition'?$intelContext->($p->[1],$p->[2]):undef;
            next if $k eq 'condition' && !defined $ctx;
            my $q=$engine->{predict}->($e,$p,$parse,$ctx) or next;
            next if ($classify->($k,$q,$dev,$f->[$c]))[0];
            my $out=$render->($k,$q);
            next if grep {($_->{branch}//'') eq $f->[0] && ($_->{col}//-1)==$j && ($_->{after}//'') eq $out} @$list;
            next unless defined $proofValue->($job,$k,$p,$out,$h->{NAME});
            push @$list,{field=>$k,code=>$code,branch=>$f->[0],id=>$f->[14],cmd=>$c,before=>$unquote->($f->[$j]),after=>$out,row=>$i,col=>$j,
                number=>$e->{number},rule=>$e->{id},source=>'learned',perlProof=>$job->{digest},confidence=>85,evidence=>scalar @{$e->{examples}},testLabel=>$e->{testLabel}//''};
        }
    },1);
};
my $record=sub {
    my ($db,$h,$r,$attrs)=@_;
    my $who=$aKey->($h->{NAME},$h->{FUUID}//'');
    my $samples=$db->{samples}||={};
    my @notes;
    my $now=time;
    for(keys %$samples){delete $samples->{$_} if $now-$samples->{$_}{at}>2592000}
    my $sig=$ruleSignature->($r,$attrs);
    my $mk=sub {
        my ($f,$rows,$i,$j,$value)=@_;
        my @new=@$rows;my @copy=@$f;$copy[$j]=$value;
        $new[$i]=join('#[NF]',@copy);
        return {%$r,'.Device_Affected_Details_new'=>MSwitch_Hex(join('#[ND]',@new))};
    };
    my $deep=$intensive->();my $multi=0;
    my $limit=0;
    $fields->($h,$r,sub {
        my ($k,$p,$code,$scope,$dev,$f,$i,$j,$c,$rows)=@_;
        my $slot=$aKey->($who,$f->[0],$j);
        my $s=$samples->{$slot};
        return unless $code || $s;
        return if $k eq 'condition' && $p->[5]=~/^".{19}/;
        if($s && $s->{watch}){
            my $e=$db->{patterns}{$s->{watch}};
            if(!$e || $sig ne $s->{sig}){
                if($e && !$e->{disabled} && $s->{old} eq $f->[$j]){$e->{returned}++;push @notes,"LERNREGEL | R$e->{localNumber} | $s->{watch} | Rücknahme"}
                delete $samples->{$slot};$s=undef;
            }else{return}
        }
        if($code){
            return if !$deep && $code eq 'DELAY_FORMAT' && scalar($ruleOptions->($f->[$j],$f->[4+$c]));
            if($deep && $code eq 'DELAY_FORMAT'){
                my @opts=$ruleOptions->($f->[$j],$f->[4+$c]);
                return if grep {($db->{memory}{$_->[0]}||{})->{disabled}} @opts;
            }
            return if ++$limit>($deep?32:8);
            return if ($db->{memory}{$k}||{})->{disabled};
            return if $s && $s->{sig} eq $sig;
            $samples->{$slot}={context=>$aKey->($f->[14],$f->[$c],$f->[4+$c],$dev),old=>$f->[$j],sig=>$sig,at=>$now,code=>$code,scope=>$scope,who=>$who};
            return;
        }
        delete $samples->{$slot};
        return if $s->{sig} eq $sig || ($db->{memory}{$k}||{})->{disabled};
        my $old=$parse->($k,$s->{old}) or return;
        my $steps=$ops->($k,$old,$p) or return;
        my $out=$rewrite->($k,$old,$steps);
        return unless defined $out && $out eq $render->($k,$p);
        my $before=$mk->($f,$rows,$i,$j,$s->{old});
        unless($ruleSignature->($before,$attrs) eq $s->{sig}){
            return unless $deep && ++$multi<=8 && ($k eq 'condition' || $k eq 'delay');
            return unless $s->{context} && $s->{context} eq $aKey->($f->[14],$f->[$c],$f->[4+$c],$dev);
            return if $k eq 'condition' && join('|',@$old[0..3,5,6]) ne join('|',@$p[0..3,5,6]);
        }
        my ($code0,$scope0)=$classify->($k,$old,$dev,$f->[$c]);
        return unless $code0 eq $s->{code} && $scope0 eq $s->{scope};
        my %delta;
        local $mswCheckAll=1;
        for my $side($before,$r){
            my (undef,$lines)=MSwitch_Diag_ConfigScan($h,$side,$attrs);
            $delta{$_}+=($side==$before?1:-1) for @$lines;
        }
        my @diff=grep {$delta{$_}} keys %delta;
        return unless @diff && (grep {index($_," | $code0 | ")>=0} @diff) && !grep {$delta{$_}<0} @diff;
        my $ex={field=>$k,steps=>$steps,scope=>$scope0,code=>$code0,input=>$render->($k,$old),output=>$out,proof=>{},map {$_=>0} qw(disabled accepted rejected checked returned errors)};
        if($k eq 'condition' && $old->[1] ne $p->[1]){
            return unless $defs{$p->[1]} && $defs{$p->[1]}{FUUID};
            $ex->{destination}=$aKey->($defs{$p->[1]}{FUUID});
        }
        my $id=$aid->($ex);
        return if !$db->{patterns}{$id} && keys(%{$db->{patterns}})>=48;
        my $e=$db->{patterns}{$id}//=$ex;
        $assignNumbers->($db) unless defined $e->{localNumber};
        return if $e->{disabled};
        my $proof=$aKey->($who,$f->[0],$c,$s->{old},$out);
        if(!exists($e->{proof}{$proof}) && keys(%{$e->{proof}})<6){
            $e->{proof}{$proof}=$who;
            push @{$e->{history}}, {device=>$h->{NAME},branch=>$f->[0],cmd=>$c,at=>time,input=>$render->($k,$old),output=>$out};
            $testNewRule->($id,$e) unless ($db->{memory}{$k}||{})->{disabled};
            push @notes,"LERNREGEL | R$e->{localNumber} | $id | $k | ".$rank->($e).'%';
        }
        my $expect=join(' ','set',$dev,$f->[$c],length($f->[2+$c])?($f->[2+$c]):());
        my $duplicates=grep {my @row=split /#\[NF\]/,$_,-1;@row>=19 && @row<=23 && $row[14] eq $f->[14] && $row[$c] eq $f->[$c] && $row[2+$c] eq $f->[2+$c] && $row[0]=~/^\Q$dev\E-AbsCmd/} @$rows;
        my $match=($duplicates==1 && $expect=~/\Aset $atom $atom(?: $atom)?\z/ && $dev ne 'MSwitch_Self')?$aKey->($f->[14],$c,$expect):'';
        $samples->{$slot}={%$s,sig=>$sig,at=>$now,watch=>$id,match=>$match};
    });
    my @keys=sort {$samples->{$a}{at}<=>$samples->{$b}{at}||$a cmp $b} keys %$samples;
    delete $samples->{shift @keys} while @keys>128;
    return \@notes;
};
my $patternsFor=sub {
    my ($db,$h,$r,$list,$notes)=@_;
    return unless keys %{$db->{patterns}||{}};
    my %index;
    for my $id(sort keys %{$db->{patterns}}){
        my $e=$db->{patterns}{$id};
        next if $e->{field} eq 'testliteral' || $e->{disabled} || ($db->{memory}{$e->{field}}||{})->{disabled} || $rank->($e)<50;
        next if $e->{testLabel} && !$devStatus->()->{demo};
        next if ($e->{testLabel}//'') eq 'TESTREGEL_PERL_1' && !$perlMode->();
        push @{$index{$e->{scope}}},$id;
    }
    $fields->($h,$r,sub {
        my ($k,$p,$code,$scope,$dev,$f,$i,$j,$c)=@_;
        return unless $code;
        my @hits=$dev eq 'FreeCmd'?():@{$index{$scope}||[]};
        # The demonstration Perl rule only covers a simple dummy state text comparison.
        if($k eq 'condition' && $code eq 'VERGLEICH_FORMAT' && $p->[2] eq 'state' && !$p->[3] && !$p->[0] && !$p->[6] && $p->[5]=~/^"/ && ($defs{$p->[1]}{TYPE}//'') eq 'dummy'){
            push @hits,@{$index{$perlDemoScope}||[]};
        }
        for my $id(@hits){
            my $e=$db->{patterns}{$id};
            next unless $e->{field} eq $k && $e->{code} eq $code;
            my $out=$rewrite->($k,$p,$e->{steps});next unless defined $out;
            my $q=$parse->($k,$out) or next;
            next if ($classify->($k,$q,$dev,$f->[$c]))[0];
            next if $e->{destination} && (!$defs{$q->[1]} || $aKey->($defs{$q->[1]}{FUUID}//'') ne $e->{destination});
            my $score=$rank->($e);
            if($perlMode->() && ($e->{perlCheck}||{})->{active}){
                next if $notes;
                $out=$externalValue->($id,$e,$p,$out,$h->{NAME});
                next unless defined $out;
            }elsif($e->{testLabel}){next}
            if($notes){push @$notes,"LERNREGEL | R$e->{localNumber} | $id | $f->[0] CMD$c | $score% | $out" if @$notes<12;next}
            next if $score<75;
            next if grep {($_->{branch}//'') eq $f->[0] && ($_->{col}//-1)==$j && ($_->{after}//'') eq $out} @$list;
            push @$list,{field=>$k,code=>$code,branch=>$f->[0],id=>$f->[14],cmd=>$c,before=>$unquote->($f->[$j]),after=>$out,row=>$i,col=>$j,rule=>$id,source=>'learned',perlProof=>($perlMode->() && ($e->{perlCheck}||{})->{active}?$e->{perlCheck}{digest}:''),confidence=>$score,evidence=>scalar keys %{$e->{proof}},testLabel=>$e->{testLabel}//''};
        }
    },$index{$perlDemoScope}?1:0);
};
my $finishPatterns=sub {
    return unless $learningOn->();
    my ($r)=@_;return if $r->{manual}||$r->{abort}||$r->{captureFailed}||$r->{phase} ne 'observe';
    my $file=$rulePath->();my $db=$ruleRead->($file);my $dirty;return unless keys %{$db->{patterns}||{}};
    for my $name(keys %{$r->{executed}||{}},keys %{$r->{firstRuntimeError}||{}}){
        next unless $defs{$name};
        my $who=$aKey->($name,$defs{$name}{FUUID}//'');
        my ($cr,$ca)=MSwitch_Diag_ConfigSnapshot($defs{$name});
        my $sig=$ruleSignature->($cr,$ca);
        next if $r->{batch} ? (($r->{learnSig}{$name}//'') ne $sig) : ($name ne $r->{device} || $diagHash->($r->{signature}//'') ne $sig);
        for my $s(values %{$db->{samples}||{}}){
            next unless $s->{watch} && $s->{who} eq $who && $s->{sig} eq $sig && !$s->{rated};
            my $e=$db->{patterns}{$s->{watch}} or next;next if $e->{disabled} || ($db->{memory}{$e->{field}}||{})->{disabled};
            if($r->{firstRuntimeError}{$name}){$e->{errors}++}
            elsif($s->{match} && $r->{executed}{$name}{$s->{match}}){$e->{checked}++}
            else{next}
            $s->{rated}=1;$dirty=1;
        }
    }
    $ruleWrite->($file,$db) if $dirty;
};
# Neu: Reiner Quelltext für externe Prüfung. Kein eval oder require des Ergebnisses.
my $perlSource=sub {
    my ($id,$e)=@_;
    die 'disabled' unless $e && !$e->{disabled} && $rank->($e)>=75;
    my $src="use strict;\nuse warnings;\n# $id / $e->{field} / parsed tokens only\nsub correct_$id {\n    my (\@v) = \@_;\n";
    my $p=$parse->($e->{field},$e->{input});
    if($e->{field} eq 'condition'){
        $src.=$p->[5]=~/^"/ ? '    return unless $v[5] =~ /\A"[A-Za-z0-9_.-]+"\z/;'."\n" : '    return unless $v[5] =~ /\A-?[0-9]+(?:\.[0-9]+)?\z/;'."\n";
    }
    $src.="    return unless \@v == ".scalar(@$p).";\n";
    for my $op(@{$e->{steps}}){
        my ($i,$from,$to)=@$op;
        die 'token' if ($from.$to)=~/[^A-Za-z0-9_.()=-]/ || $i!~/^[0-6]$/;
        $src.=$e->{field} eq 'delay'?"    return unless \$v[$i] =~ /\\A[0-9]\\z/;\n    \$v[$i] = '0'.\$v[$i];\n":"    return unless \$v[$i] eq '$from';\n    \$v[$i] = '$to';\n";
    }
    return $src."    return \\\@v;\n}\n1;\n";
};


my $remember=sub {
    my ($v,$n,$answer,$choice)=@_;
    my $kind=$v->{rule}||$v->{field};
    if($kind=~/^I_/){
        return unless $perlMode->();
        $getIntel->()->{feedback}->($intelPath->(0),$kind,$answer,$v->{before},$parse);
        return;
    }
    if($kind=~/^R_/){
        my $file=$rulePath->();my $db=$ruleRead->($file);
        my $e=$db->{patterns}{$kind} or return;
        return if $e->{disabled};
        ++$e->{$answer};
        if($answer eq 'accepted' && $defs{$n} && !$e->{testLabel}){
            my ($cr,$ca)=MSwitch_Diag_ConfigSnapshot($defs{$n});
            $record->($db,$defs{$n},$cr,$ca);
        }
        $ruleWrite->($file,$db);return;
    }
    return unless $kinds{$kind};
    my $file=$rulePath->();
    my $db=$ruleRead->($file);
    my $e=$db->{memory}{$kind}//={};
    return if $e->{disabled};
    $e->{$answer}++ if ($e->{$answer}//0)<99999999;
    if($answer eq 'accepted'){
        my $key=$diagHash->(join('|',$n,$v->{branch}//'', $v->{cmd}//'', $v->{field}));
        $boundedPair->($e->{watch}//={},$key,$diagHash->($v->{before}));
        if($choice && $kind eq 'target'){
            $boundedPair->($e->{pairs}//={},$diagHash->($v->{before}),$diagHash->($choice."\0".($defs{$choice}{FUUID}//'')));
        }elsif($kind=~/^(reading|reference|command|argument)$/){
            $boundedPair->($e->{pairs}//={},$diagHash->($v->{before}),$diagHash->($v->{after}));
        }
    }
    $ruleWrite->($file,$db);
};
$feedback=sub {return 1 unless $learningOn->();my $ok=eval {$remember->(@_);1};return $ok?1:0};
$learnedTarget=sub {
    my ($old,$choices)=@_;
    my $db=$storeNow->();
    my $e=$db->{memory}{target}||{};
    my $hash=$e->{pairs}{$diagHash->($old)};
    for my $c (@$choices){
        my $id=$c->{name};
        $c->{preferred}=1 if !$e->{disabled} && $hash && $hash eq $diagHash->($id."\0".($defs{$id}{FUUID}//''));

        $c->{room}=AttrVal($id,'room','');
    }
    @$choices=sort {($b->{preferred}//0)<=>($a->{preferred}//0)||length($b->{why})<=>length($a->{why})||$a->{name} cmp $b->{name}} @$choices;
};

# Neu: kurzlebige FHEM-Geräte, eigene Regeldatei und identischer Replay-Pfad.
my $labBusy=0;
my $labRun=sub {
    die 'busy' if $labBusy;
    my $load=MSwitch_Test_Load(); die $load if $load;
    require File::Temp;
    my $tmp=File::Temp->newdir();
    my $api8=MSwitch_Diag_Load();
    my $target='MSW_Lernlabor_Ziel';
    my @names=qw(MSW_Lernlabor_A MSW_Lernlabor_B MSW_Lernlabor_C);
    return MSwitch_UI_JSON({ok=>0,reason=>'collision'}) if grep {exists $defs{$_}} ($target,@names);
    my (@created,@steps,$replay,$score,$pattern,$perlDemo);
    my %previous=map {$_=>$data{MSwitch}{$_}} grep {exists $data{MSwitch}{$_}} @names;
    $labBusy=1;
    my $ok=eval {
        for my $n ($target,@names){
            my $type=$n eq $target?'dummy':'MSwitch';
            die 'name in use' if exists $defs{$n};
            # Private child only. Never publish events to FHEM from the laboratory.
            $defs{$n}={NAME=>$n,TYPE=>$type,FUUID=>"lab-$n",READINGS=>{},helper=>{}};
            $attr{$n}={room=>'00_Testlauf',disable=>1,MSwitch_Mode=>'Notify'};
            my $h=$defs{$n} or die 'define';
            push @created,[$n,$h];

            if($type eq 'dummy'){MSwitch_Test_Reading($n,'state','off');next}
            MSwitch_Test_Attr($h,'disable',1);
            MSwitch_Test_Attr($h,'MSwitch_Mode','Notify');
        }
        local $main::mswLearningLabPath="$tmp/rules.json";
        for my $i(0..2){
            my $n=$names[$i];
            my $h=$defs{$n};
            my $text=(qw(on off open))[$i];
            my $before="[$target:state] = \"$text\"";
            my $after="[$target:state] eq \"$text\"";
            my $set=sub {
                my $row=MSwitch_Test_Row($target,1,1,{cond=>$_[0],off=>'no_action'});
                local $h->{helper}{mswTestRun}={rows=>[$row]};
                MSwitch_Test_Config($h,{id=>1,rowid=>1});
            };
            $set->($before);
            my ($r,$a,$sig)=MSwitch_Diag_ConfigSnapshot($h);
            my (undef,$lines)=MSwitch_Diag_ConfigScan($h,$r,$a);
            die 'scan' unless grep {/VERGLEICH_FORMAT/} @$lines;
            $api8->{Audit}->('observe',$h,$r,$a,$sig);
            my $plan=MSwitch_Diag_RepairPlan($h,$r,$a,$sig);
            if($i==2 && $perlMode->()){
                die 'unapproved' if $plan;
                my $file=$rulePath->();
                my $db=$ruleRead->($file);
                my $e=$db->{patterns}{$pattern};
                die 'isolation' unless $e->{perlCheck}{ok};
                # Nur die isolierte Laborkopie für den Übertragungstest freigeben.
                $e->{perlCheck}{active}=1;
                $ruleWrite->($file,$db);
                $plan=MSwitch_Diag_RepairPlan($h,$r,$a,$sig);
                die 'external' unless $plan && $plan->{preview}{perlProof};
                my $job=$compileRule->($pattern,$e);
                $perlDemo={passed=>$e->{perlCheck}{passed},total=>$e->{perlCheck}{total},source=>$job->{source}};
                delete $e->{perlCheck};$ruleWrite->($file,$db);
                die 'revoke' if MSwitch_Diag_RepairPlan($h,$r,$a,$sig);
            }
            if($i==2){
                die 'transfer' unless $plan && $plan->{preview}{after} eq $after && $plan->{preview}{rule} eq $pattern;
            }else{
                die 'premature' if $plan;
                $set->($after);
                $api8->{Audit}->('observe',$h,MSwitch_Diag_ConfigSnapshot($h));
            }
            my $db=$api8->{Audit}->('database');
            ($pattern)=keys %{$db->{patterns}};
            my $e=$db->{patterns}{$pattern} or die 'pattern';
            my $count=scalar keys %{$e->{proof}};
            die 'count' if $count!=($i==0?1:2);
            $score=$rank->($e);
            push @steps,{name=>$n,before=>$before,after=>$after,score=>$score,count=>$count};
        }
        my ($plan)=MSwitch_Test_Plan('MSwitch_Test');
        my ($probe)=grep {$_->{label} eq "Replay $pattern"} @$plan;
        die 'replay' unless $probe && $probe->{probe}->($defs{$names[2]})==1;
        $replay='T'.$probe->{id};
        if($perlDemo){
            my ($pt)=grep {$_->{label} eq "Perl $pattern"} @$plan;
            die 'perl replay' unless $pt && $pt->{probe}->($defs{$names[2]})==1;
            $perlDemo->{replay}='T'.$pt->{id};
        }
        1;
    };
    my $error=$@;
    my @left;
    for my $item(reverse @created){
        my ($n,$h)=@$item;
        if(exists($defs{$n}) && $defs{$n}==$h){delete $defs{$n};delete $attr{$n}}
        if(!exists($defs{$n}) && $n ne $target){
            if(exists $previous{$n}){$data{MSwitch}{$n}=$previous{$n}}
            else{delete $data{MSwitch}{$n}}
        }
        push @left,$n if exists $defs{$n};
    }
    $labBusy=0;

    return MSwitch_UI_JSON({ok=>0,reason=>'cleanup',left=>\@left}) if @left;
    return MSwitch_UI_JSON({ok=>0,reason=>'failed',detail=>substr($error,0,180)}) unless $ok;
    return MSwitch_UI_JSON({ok=>1,steps=>\@steps,replay=>$replay,pattern=>$pattern,perlDemo=>$perlDemo||{}});
};


# Explicit transfer of only the two immutable teaching rules into the regular registry.
my $promoteDemo=sub {
    my ($k,$e,$stillCurrent)=@_;
    die 'developer locked' unless $devStatus->()->{demo};
    die 'learning off' unless $learningOn->();
    die 'busy' if MSwitch_Diag_OnceLocked() || MSwitch_Ext_Active('test') || ($data{MSwitch}{runningbackup}//'') eq 'ja';
    my $isLiteral=$k eq 'literal';
    die 'demo type' unless $isLiteral || $k eq 'perl';
    if($isLiteral){
        my ($x,$y)=('1 == 1','"eins" eq "eins"');
        $e={field=>'testliteral',scope=>$literalScope,code=>'TESTREGEL_BEDINGUNG',input=>$x,output=>$y,
            steps=>$ops->('testliteral',$parse->('testliteral',$x),$parse->('testliteral',$y)),
            proof=>{map {$aKey->('TESTREGEL_BEDINGUNG_1',$_)=>$_} qw(TESTREGEL_A TESTREGEL_B)},
            history=>[map {{device=>$_,branch=>'Testzweig',cmd=>1,at=>time,input=>$x,output=>$y}} qw(TESTREGEL_A TESTREGEL_B)],
            map {$_=>0} qw(disabled accepted rejected returned errors checked)};
    }else{
        die 'demo scope' unless $e->{scope} eq $perlDemoScope;
        $_->{at}=time for @{$e->{history}};
    }
    $e->{testLabel}=$isLiteral?'TESTREGEL_BEDINGUNG_1':'TESTREGEL_PERL_1';
    my $id=$aid->($e);
    my $file=$rulePath->();
    my $db=$ruleRead->($file);
    die 'already in registry' if exists $db->{patterns}{$id};
    my $stamp=$json->($db);
    my $install=sub {
        die 'demo changed' unless $devStatus->()->{demo} && $stillCurrent->() && $learningOn->() && !MSwitch_Diag_OnceLocked() && !MSwitch_Ext_Active('test') && ($data{MSwitch}{runningbackup}//'') ne 'ja';
        my $fresh=$ruleRead->($file);$fresh->{patterns}||={};
        die 'registry changed' unless $json->($fresh) eq $stamp && !exists $fresh->{patterns}{$id};
        $fresh->{patterns}{$id}=$e;
        $ruleWrite->($file,$fresh);
        return MSwitch_UI_JSON({ok=>1,id=>$id,testLabel=>$e->{testLabel}});
    };
    return $install->() if $isLiteral;
    my $job=$compileRule->($id,$e) or die 'enable Perl learning';
    return $submit->(sub {$perlEngine->{verify}->($job,$json)},sub {
        my ($result,$err)=@_;
        return if $err;
        return MSwitch_UI_JSON({ok=>0,reason=>'test failed',test=>$result}) unless $result && $result->{ok} && $perlMode->();
        $reviewRule->($id,$e,$job,$result);
        $e->{perlCheck}{reviewed}=1;
        $e->{perlCheck}{active}=1;
        return $install->();
    },1);
};
my $upload;
$api->{C2PerlAllowed}=sub {return $devStatus->()->{perl}};
my $manage=$api->{Manage}=sub {
    my ($op,$id,$arg)=@_;
    if($op eq 'perlpoll' || $op eq 'perlcancel'){
        die 'id' unless defined($id) && $id=~/^[0-9a-f-]{3,48}$/;
        return $queue->()->{poll}->($id,$op eq 'perlcancel');
    }
    $id=~s{/(?:condition|command|argument|delay|testliteral)/[0-9]+pct/OK\d+/ERR\d+\z}{} if defined $id;
    die 'busy' if MSwitch_Diag_OnceLocked() || MSwitch_Ext_Active('test') || ($data{MSwitch}{runningbackup}//'') eq 'ja';
    # BEGIN TEMPORARY TESTREGEL_DEMO – nur getrennte Simulationsdatei.
    if($op eq 'intelligence' || $op eq 'inteldemo'){return $intelManage->($op eq 'inteldemo'?1:0,$id,$arg)}
    if($op eq 'testdemo'){
        die 'developer locked' unless $devStatus->()->{demo};
        die 'Perl unavailable' if !$devStatus->()->{perl} && ($arg//'')=~/^perl[.]/;
        my $demo=$getDevBundle->()->{demo};
        die ($@||'demo unavailable') unless ref($demo) eq 'CODE';
        return $demo->($id,$arg,$parse,$render,$ops,$json,$diagHash,$aid,$getPerlEngine,$submit,$promoteDemo);
    }
    # END TEMPORARY TESTREGEL_DEMO
    die 'learning off' unless $learningOn->();
    my $file=$rulePath->();
    my $db=$ruleRead->($file);
    my $pack=sub {
        my ($d)=@_;
        return {version=>1,memory=>$cleanMemory->($d->{memory}||{}),rules=>$d->{rules}||{}};
    };
    my $body=MSwitch_UI_JSON($pack->($db));
    my $revision=sub {$diagHash->(MSwitch_UI_JSON($pack->($db)).$json->($db->{patterns}||{}))};
    my $rev=$revision->();
    if($op=~/\Aperl(?:test|approve|revoke)\z/){
        die 'stale' unless @_==3 && $perlMode->() && $arg eq $rev && $id=~/\AR_[0-9a-f]{24}\z/;
        my $e=$db->{patterns}{$id} or die 'unknown';
        if($op eq 'perlrevoke'){
            delete $e->{perlCheck};
            $ruleWrite->($file,$db);
            return MSwitch_UI_JSON({ok=>1});
        }
        die 'parent' if ($db->{memory}{$e->{field}}||{})->{disabled};
        my $job=$compileRule->($id,$e) or die 'generator unavailable';
        my $last=$e->{perlCheck}||{};
        if($op eq 'perlapprove'){
            die 'review' unless $last->{ok} && $last->{reviewed} && $last->{digest} eq $job->{digest};
        }
        return $submit->(sub {$perlEngine->{verify}->($job,$json)},sub {
            my ($test,$err)=@_;
            return if $err;
            die 'busy' if MSwitch_Diag_OnceLocked() || MSwitch_Ext_Active('test');
            $db=$ruleRead->($file);
            die 'stale' unless $revision->() eq $rev;
            my $current=$db->{patterns}{$id} or die 'gone';
            my $fresh=$compileRule->($id,$current) or die 'disabled';
            die 'changed' unless $fresh->{digest} eq $job->{digest};
            $reviewRule->($id,$current,$fresh,$test);
            $current->{perlCheck}{reviewed}=1 if $test->{ok};
            $current->{perlCheck}{active}=1 if $test->{ok} && $op eq 'perlapprove';
            $ruleWrite->($file,$db);
            return MSwitch_UI_JSON({ok=>1,source=>$fresh->{source},test=>$test,revision=>$revision->(),active=>$current->{perlCheck}{active}});
        },1);
    }
    if($op eq 'lab' && ($id//'') eq 'run'){
        return $submit->($labRun,sub {
            my ($reply,$err)=@_;
            return if $err;
            my $x=JSON::PP->new->decode($reply);
            if(my $why=delete $x->{detail}){Log3('MSwitch_Config',2,"MSwitch learning lab: $why")}
            return MSwitch_UI_JSON($x);
        },1,18);
    }
    if($op eq 'labsource'){
        my $x='[MSW_Lernlabor_Ziel:state] = "on"';
        my $y='[MSW_Lernlabor_Ziel:state] eq "on"';
        my $p=$parse->('condition',$x);
        my $q=$parse->('condition',$y);
        my $e={input=>$x,field=>'condition',steps=>$ops->('condition',$p,$q),proof=>{A=>'A',B=>'B'},disabled=>0,map {$_=>0} qw(accepted rejected returned checked errors)};
        return MSwitch_UI_JSON({ok=>1,source=>$perlSource->('R_Lernlabor',$e)});
    }
    if($op eq 'panel'){
        my @cards;
        for my $key(sort keys %{$db->{patterns}||{}}){
            my $e=$db->{patterns}{$key};
            next if $e->{testLabel} && !$devStatus->()->{demo};
            my $parent=($db->{memory}{$e->{field} eq 'testliteral'?'condition':$e->{field}}||{})->{disabled}||0;
            my $score=$rank->($e);
            my $hist=$e->{history}||[];
            my $count=scalar keys %{$e->{proof}};
            my $source=$e->{disabled}||$parent||$score<75?0:1;
            my $pm=$perlMode->();
            my $state=$e->{perlCheck}||{};
            my $eligible=$source && $e->{field} ne 'testliteral' && @{$e->{history}||[]}>=2;
            my $job=$pm && $eligible ? $compileRule->($key,$e) : undef;
            my $matches=$job && ($state->{digest}//'') eq $job->{digest};
            push @cards,{id=>$key,perlEligible=>$eligible?1:0,perlActive=>($matches && $state->{active}?1:0),perlStored=>($state->{active}?1:0),
                perlPassed=>($matches?$state->{passed}:''),perlTotal=>($matches?$state->{total}:''),score=>$score,parent=>$parent,preview=>$source,count=>$count,
                history=>$hist,input=>$e->{input},output=>$e->{output},field=>$e->{field},code=>$e->{code},testLabel=>$e->{testLabel}//'',testLiteral=>($e->{field} eq 'testliteral'?1:0),
                map {$_=>$e->{$_}//0} qw(disabled accepted rejected returned errors checked)};
        }
        for my $key(sort keys %{$db->{rules}||{}}){
            my $count=scalar @{$db->{rules}{$key}{examples}};
            next unless $count;
            my $e=$db->{memory}{$key}||{};
            my $history=$db->{delayHistory}{$key}||[];
            my $v=int(100*(1+($e->{accepted}//0)-($e->{returned}//0))/(2+($e->{accepted}//0)+($e->{rejected}//0)));
            push @cards,{id=>$key,field=>'delay',code=>'DELAY_FORMAT',score=>$v<0?0:$v,count=>$count,
                history=>$history,base=>1,preview=>($count>=2&&!$e->{disabled})?1:0,
                map {$_=>$e->{$_}//0} qw(disabled accepted rejected returned)};
        }
        for my $card(@cards){$card->{number}=$numberFor->($card->{id},$db,$card->{code})}
        my $dev=$devStatus->();
        return MSwitch_UI_JSON({ok=>1,devHardware=>$dev->{hardware},publicLabel=>MSwitch_Config_String("c1147"),perlPublic=>$featureMode->("perl") eq "local"?1:0,demoPublic=>$featureMode->("demo") eq "local"?1:0,devPerlAvailable=>$dev->{perl},devDemoAvailable=>$dev->{demo},devReason=>$dev->{reason},
            devLabels=>[map {MSwitch_Config_String('c'.$_)} 960..969],perlMode=>$perlMode->()?1:0,perlLabels=>[map {MSwitch_Config_String("c".$_)} 821..849],cards=>\@cards,revision=>$rev,labels=>[map {MSwitch_Config_String('c'.$_)} 760..820],helpKeys=>[qw(argument command condition delay delay_comma delay_pad_hour delay_pad_minute delay_pad_second delay_seconds_long_hour delay_seconds_short_hour delay_trim reading reference storage target timer)]});
    }
    if($op eq 'source' && $arg eq $rev){
        my $e=$db->{patterns}{$id};
        if($e){
            die 'parent' if ($db->{memory}{$e->{field}}||{})->{disabled};
            return MSwitch_UI_JSON({ok=>1,source=>$perlSource->($id,$e)});
        }
        die 'rule' unless $ruleIds{$id} && @{$db->{rules}{$id}{examples}||[]}>=2 && !($db->{memory}{$id}||{})->{disabled};
        my %ops=(
            delay_pad_hour=>q!return "0$x" if $x =~ /\A[0-9]:[0-5][0-9]:[0-5][0-9]\z/;!,
            delay_seconds_short_hour=>q!return $1*3600+$2*60+$3 if $x =~ /\A([0-9]):([0-5][0-9]):([0-5][0-9])\z/ && $1+$2+$3>0;!,
            delay_seconds_long_hour=>q!return $1*3600+$2*60+$3 if $x =~ /\A([0-9]{3}):([0-5][0-9]):([0-5][0-9])\z/;!,
            delay_trim=>q!return $1 if $x =~ /\A *([0-9]+(?:\.[0-9]+)?|[0-9]{2}:[0-5][0-9]:[0-5][0-9]) *\z/ && $1 ne $x;!,
            delay_comma=>q!return "$1.$2" if $x =~ /\A([0-9]+),([0-9]+)\z/;!,
            delay_pad_minute=>q!return "$1:0$2:$3" if $x =~ /\A(\d\d):(\d):([0-5]\d)\z/;!,
            delay_pad_second=>q!return "$1:$2:0$3" if $x =~ /\A(\d\d):([0-5]\d):(\d)\z/;!
        );
        die 'unsupported' unless $ops{$id};
        return MSwitch_UI_JSON({ok=>1,source=>"use strict;\nuse warnings;\nsub correct_$id {\n    my (\$x,\$mode)=\@_;\n    return unless \$mode =~ /\\Adelay[012]\\z/ && length(\$x)<=32;\n    $ops{$id}\n    return;\n}\n1;\n"});
    }
    if($op eq 'perl'){
        die 'explicit opt-in' unless ($arg//'') eq 'preview' && $id=~/\AR_[a-f0-9]{24}\z/;
        return $perlSource->($id,$db->{patterns}{$id});
    }
    if($op eq 'inspect'){
        my $e=$db->{patterns}{$id} or die 'rule';
        return MSwitch_UI_JSON({%$e,confidence=>$rank->($e),id=>$id,ok=>1});
    }
    if ($op eq 'export'){return $body}
    if ($op eq 'chunk'){
        die 'data' unless $id=~/\A[a-f0-9]{24}\z/ && $arg=~/\A(?:[a-f0-9]{2}){1,900}\z/;
        $upload={id=>$id,at=>time,buf=>''} unless $upload && $upload->{id} eq $id && time-$upload->{at}<180;
        die 'limit' if length($upload->{buf})+length($arg)>160000;
        $upload->{buf}.=$arg;
        return MSwitch_UI_JSON({ok=>1});
    }
    if ($op eq 'import'){
        die 'stale' unless $upload && $id eq $upload->{id} && time-$upload->{at}<180 && $arg eq $rev;
        require JSON::PP;
        my $x=JSON::PP->new->max_depth(8)->decode(pack('H*',$upload->{buf}));
        $upload=undef;
        die 'format' unless ref($x) eq 'HASH' && ($x->{version}//0)==1 && ref($x->{rules}) eq 'HASH' && ref($x->{memory}) eq 'HASH';
        my $d=$pack->($x);
        for my $k(keys %{$d->{rules}}){
            my $row=$d->{rules}{$k};
            die 'rule' unless $ruleIds{$k} && ref($row) eq 'HASH' && keys(%$row)==1 && ref($row->{examples}) eq 'ARRAY' && @{$row->{examples}}<=4;
            my %uniq;
            die 'example' if grep { !defined || ref || !/\A[0-9a-f]{64}\z/ || $uniq{$_}++ } @{$row->{examples}};
        }
        $db->{memory}=$d->{memory};$db->{rules}=$d->{rules};$db->{delayHistory}={};
        $ruleWrite->($file,$db);
    } elsif($op ne 'list' && exists $db->{patterns}{$id}){
        die 'stale' unless $arg eq $rev;
        if($op eq 'delete'){
            my $scope=$db->{patterns}{$id}{scope};
            delete $db->{patterns}{$id};
            for my $slot(keys %{$db->{samples}}){
                delete $db->{samples}{$slot} if ($db->{samples}{$slot}{watch}//'') eq $id || (!$db->{samples}{$slot}{watch} && ($db->{samples}{$slot}{scope}//'') eq $scope);
            }
        }elsif($op eq 'disable'||$op eq 'enable'){
            die 'developer locked' if $op eq 'enable' && $db->{patterns}{$id}{testLabel} && !$devStatus->()->{demo};
            $db->{patterns}{$id}{disabled}=0+($op eq 'disable');
        }else{die 'op'}
        $ruleWrite->($file,$db);
    } elsif($op ne 'list'){
        die 'stale' unless $kinds{$id} && $arg eq $rev;
        if ($op eq 'delete'){
            delete $db->{memory}{$id};delete $db->{rules}{$id};delete $db->{delayHistory}{$id};
            for my $w(values %{$db->{pending}}){@{$w->{items}}=grep {$_->{rule} ne $id} @{$w->{items}}}
        }elsif($op eq 'disable'||$op eq 'enable'){
            $db->{memory}{$id}{disabled}=$op eq 'disable'?1:0;
        }else{die 'op'}
        $ruleWrite->($file,$db);
    }
    my @rows;
    for my $id(sort keys %{$db->{patterns}||{}}){
        my $e=$db->{patterns}{$id};
        my $score=$rank->($e);
        push @rows,{number=>$numberFor->($id,$db),id=>$id."/".$e->{field}."/".$score."pct/OK".$e->{checked}."/ERR".$e->{errors},learnable=>1,examples=>scalar(keys %{$e->{proof}}),pending=>0,score=>$score,field=>$e->{field},map {$_=>$e->{$_}} qw(accepted rejected returned disabled checked errors)};
    }
    for my $k(sort keys %kinds){
        my $e=$db->{memory}{$k}||{};
        my $ex=scalar @{($db->{rules}{$k}||{})->{examples}||[]};
        my $pend=grep {my $row=$_;grep {$_->{rule} eq $k} @{$row->{items}}} values %{$db->{pending}};
        push @rows,{number=>$ruleNo{$k},id=>$k,label=>($baseNames{$k}?MSwitch_Config_String('c'.$baseNames{$k}):$k),help=>($baseNames{$k}?MSwitch_Config_String('c'.($baseNames{$k}+20)):''),examples=>$ex,pending=>$pend,learnable=>$ruleIds{$k}||0,map {$_=>$e->{$_}//0} qw(disabled accepted rejected checked returned)};
    }
    @rows=sort {substr($main::a->{number},1)<=>substr($main::b->{number},1)} @rows;
    return MSwitch_UI_JSON({ok=>1,profileLabels=>[map {MSwitch_Config_String('c'.$_)} 980..985],profile=>($intensive->()?"aggressive":"standard"),rows=>\@rows,revision=>$revision->(),bytes=>(-s $file)||0});
};

my $ruleCandidates=sub {
    my ($h,$r,$a,$enabled,$limit,$signature)=@_;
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
    my $reuse=$mswScanCache && !$mswCheckAll && $mswScanCache->{baseline}
        && $mswScanCache->{snapshot}==$r && $mswScanCache->{attrs}==$a
        && $mswScanCache->{signature} eq $diagHash->($signature);
    my ($before,$lines)=$reuse ? @{$mswScanCache->{baseline}} : MSwitch_Diag_ConfigScan($h,$r,$a);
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
                last ROW if @valid>=($limit>8?12:4);
                last if defined $enabled; # Nur ein Vorschlag pro Feld, alternative Darstellungen nicht doppelt zaehlen.
            }
        }
    }
    return \@valid;
};
my $ruleObserve=sub {
    return [] unless $learningOn->();
    my ($h,$r,$a,$signature)=@_;
    require Fcntl;
    my $file=$rulePath->();
    my $key=$diagHash->($h->{NAME});
    # Keine Schreibvorgaenge fuer Devices ohne passenden Befund oder offene Probe.
    my $possible=$ruleCandidates->($h,$r,$a,undef,$intensive->()?16:8,$signature);
    my $current=$ruleRead->($file);
    my $watch=grep {keys %{$_->{watch}||{}}} values %{$current->{memory}||{}};
    my @again;
    if($watch){
        my ($choices)=$study->($h,$r,$a,$signature,$current);
        for my $v(@$choices){
            my $kind=$v->{rule}||$v->{field};
            my $k=$diagHash->(join('|',$h->{NAME},$v->{branch}//'', $v->{cmd}//'', $v->{field}));
            my $entry=($current->{memory}{$kind}||{})->{watch}||{};
            push @again,[$kind,$k] if ($entry->{$k}//'') eq $diagHash->($v->{before});
        }
    }
    my @info;
    $patternsFor->($current,$h,$r,undef,\@info);
    my $who=$aKey->($h->{NAME},$h->{FUUID}//'');
    my $needs=grep {$_->{who} eq $who} values %{$current->{samples}||{}};
    if(!$needs){$fields->($h,$r,sub {$needs=1 if $_[2]})}
    return \@info unless $needs || @again || @$possible || exists($current->{pending}{$key});
    sysopen(my $lock,$file.'.lock',Fcntl::O_RDWR()|Fcntl::O_CREAT()|Fcntl::O_NOFOLLOW()|Fcntl::O_NONBLOCK(),0600) or die 'Regelspeicher: Sperre nicht verfuegbar';
    my @st=stat($lock);
    die 'Regelspeicher: ungueltige Sperre' unless -f $lock && @st && $st[4]==$> && $st[3]==1;
    flock($lock,Fcntl::LOCK_EX()|Fcntl::LOCK_NB()) or die 'Regelspeicher: paralleler Schreibvorgang';
    my $store=$ruleRead->($file);
    my @messages=(@info,@{$record->($store,$h,$r,$a)});
    for my $pair(@again){
        my ($kind,$id)=@$pair;
        next unless delete $store->{memory}{$kind}{watch}{$id};
        ++$store->{memory}{$kind}{returned};
        push @messages,"HINWEIS | KORREKTUR_WIEDERHOLT | ".$numberFor->($kind,$store)." $kind: Korrigierter Wert erneut gefunden. Ursache vor erneuter Übernahme prüfen.";
    }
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
            next if ($store->{memory}{$sample->{rule}}||{})->{disabled};
            my $e=$store->{rules}{$sample->{rule}} //= {examples=>[]};
            next if grep {$_ eq $sample->{example}} @{$e->{examples}};
            next if @{$e->{examples}}>=4;
            push @{$e->{examples}},$sample->{example};
            if(my $info=$sample->{info}){
                my $history=$store->{delayHistory}{$sample->{rule}}//=[];
                push @$history,{%$info,device=>$h->{NAME},at=>time} if @$history<4;
            }
            my $n=scalar @{$e->{examples}};
            push @messages,"LERNREGEL | $ruleNo{$sample->{rule}} | $sample->{rule} | $n verschiedene verifizierte Beispiele".($n>=2?' | Vorschlaege freigegeben, nur nach Bestaetigung':' | weiteres Beispiel erforderlich');
        }
    }
    if (@$possible) {
        $store->{pending}{$key}={at=>time,items=>[map {+{rule=>$_->{rule},after=>$_->{after},example=>$_->{example},findings=>$_->{findings},info=>{input=>$_->{preview}{before},output=>$_->{preview}{after},branch=>$_->{preview}{branch},cmd=>$_->{preview}{cmd}}}} @$possible]};
    }
    $ruleWrite->($file,$store) if @$possible || @again || exists($current->{pending}{$key}) || $json->($store) ne $json->($current);
    if($MSwitch_Diag_OnceRun && $perlMode->() && !$mswLearningLabPath
        && ($json->($store->{patterns}||{}) ne $json->($current->{patterns}||{}) || $json->($store->{rules}||{}) ne $json->($current->{rules}||{}))){
        $MSwitch_Diag_OnceRun->{intelEvidenceChanged}=1;
    }
    return \@messages;
};

# Neu: Kandidaten als kleine Feldbeschreibungen sammeln. Nur das ausgewählte
# Feld wird in eine vollständige Konfiguration kopiert und gegengeprüft.
my $brackets=sub {
    my ($x)=@_;
    return if length($x)>1000 || $x!~/\A\(/;
    my $depth=($x=~tr/(//)-($x=~tr/)//);
    return unless abs($depth)==1;
    my $y=$x;
    if ($depth==1){$y.=')'}else{return unless $y=~s/\)\s*\z//}
    my $numeric=qr/\[[A-Za-z0-9_.-]+:[A-Za-z0-9_.-]+:d\]/;
    my $clock=qr/(?:[01][0-9]|2[0-3]):[0-5][0-9]/;
    my $atom=qr/(?:$numeric *(?:==|!=|>=|<=|>|<) *(?:-?[0-9]+(?:\.[0-9]+)?|$numeric)|\[!?$clock-$clock\])/;
    my ($d,$op)=(0,'');
    pos($y)=0;
    while(1){
        return unless $y=~/\G *((?:\( *)*)$atom *((?:\) *)*)/gc;
        my ($l,$r)=($1,$2);$d+=($l=~tr/(//);$d-=($r=~tr/)//);
        last if pos($y)==length($y);
        return unless $d>0 && $y=~/\G(AND|OR) +/gc && (!$op||$op eq $1);
        $op=$1;
    }
    return $d==0?$y:undef;
};
my $durationFix=sub {
    my ($v)=@_;
    return unless $v=~/\A(\d\d):(\d\d):(\d\d)\z/ && ($2>59||$3>59);
    my $t=$1*3600+$2*60+$3;
    return $t<360000?sprintf('%02d:%02d:%02d',int($t/3600),int($t/60)%60,$t%60):"$t";
};
my $sameCase=sub {
    my ($x,@values)=@_;
    return unless defined $x && $x=~/\A[A-Za-z0-9_.-]{1,100}\z/;
    return if grep {$_ eq $x} @values;
    my @hits=grep {lc($_) eq lc($x)} @values;
    return @hits==1?$hits[0]:undef;
};
my $timerFix=sub {
    my ($time)=@_;
    return unless length($time)<8192 && index($time,'[NEXTTIMER]')>=0;
    my (@out,%seen);
    for my $spec (split /\[NEXTTIMER\]/,$time,-1) {
        my $x=$spec;$x=~s/#\[dp\]/:/g;
        return unless $x=~/\ATIME=(?:[01]\d|2[0-3]):[0-5]\d(?::[0-5]\d)?(?:\|ID=\d+)?\|?\z/;
        push @out,$spec unless $seen{$spec}++;
    }
    my $new=join('[NEXTTIMER]',@out);
    return $new ne $time?$new:undef;
};
my $buildReferences=sub {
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
my $referenceText=sub {
    return $buildReferences->(@_) unless $mswScanCache && $_[0]==$mswScanCache->{snapshot} && $_[1]==$mswScanCache->{attrs};
    return $mswScanCache->{refs}//=$buildReferences->(@_);
};
my $used=sub {
    # Vorher: neu
    my ($text,$key)=@_;
    return $text =~ /(?<![A-Za-z0-9_.-])\Q$key\E(?:-AbsCmd\d+)?(?![A-Za-z0-9_.-])/ ? 1:0;
};
# Bestätigte Einzeländerungen. Die Oberfläche erhält nur eine Auswahlkennung.
my $guided=sub {
    my ($h,$r,$a,$rows,$list)=@_;
    my $details='.Device_Affected_Details_new';
    my $listed='.Device_Affected';
    my (%ids,%by,%listed,%reserved,%seen);
    my @branches=split /,/,($r->{$listed}//''),-1;
    $listed{$_}++ for @branches;
    my @raw;@raw=split /#\[ND\]/,MSwitch_Asc($r->{$details}),-1 if ($r->{$details}//'')=~/\A(?:[a-fA-F0-9]{2})+\z/;
    for my $i(0..$#raw){
        my @f=split /#\[NF\]/,$raw[$i],-1;
        next unless @f>=19 && @f<=23 && $f[0]=~/\A[\w.-]+(?:-AbsCmd\d+)?\z/;
        push @{$by{$f[0]}},$i;
        $ids{$f[14]}++ if $f[14]=~/^\d+$/;
    }
    my @routes=split /\n/,($r->{'.Distributor'}//''),-1;
    for (@routes){$reserved{$1}=1 if /=>cmd[12] +ID +(\d+)/}
    for my $i(1..5){
        my $time=$r->{".Trigger_time_$i"}//'';
        while($time=~/\bID=(\d+)/g){$reserved{$1}=1}
    }
    my $free=1;
    ++$free while $ids{$free} || $reserved{$free};
    my @active=sort {$main::a <=> $main::b} grep {$_ ne '0' && $_=~/^\d+$/} keys %ids;
    my ($budget,$count)=(4194304,0);
    my $offer=sub {
        my ($code,$key,$label,$before,$after,$new)=@_;
        if($count>=256 || $budget<length($new)){$_->{limited}=1 for @$list;return}
        $budget-=length($new);++$count;
        return if !defined($new) || $before eq $after || length($new)>1048576;
        return if $seen{join("\0",$code,$key,$label,$after)}++;
        push @$list,{field=>'guided',branch=>$label,code=>$code,before=>$before,after=>$after,
           editKey=>$key,changeHash=>$diagHash->($new),_value=>$new};
    };
    my $branchEdit=sub {
        my ($idx,$f,$code,$label,$before,$after)=@_;
        my @updated=@raw;
        $updated[$idx]=join('#[NF]',@$f);
        $offer->($code,$details,$label,$before,$after,MSwitch_Hex(join('#[ND]',@updated)));
    };
    for my $key(sort keys %listed){
        next unless $listed{$key}>1 && $key=~/\A[\w.-]+\z/ && $key ne 'no_device';
        my $first=0;
        my $next=join(',',grep {$_ ne $key || !$first++} @branches);
        $offer->('ZWEIG_DOPPELT',$listed,$key,$r->{$listed},$next,$next);
    }
    for my $key(sort keys %by){
        my @idx=@{$by{$key}};
        if(@idx>1){
            my %dup=map {$_=>1} @idx;
            for my $keep(@idx){
                my @out=map {$raw[$_]} grep {!$dup{$_} || $_==$keep} 0..$#raw;
                $offer->('ZWEIG_DOPPELT',$details,$key.' #'.($keep+1),join("\n",@raw[@idx]),$raw[$keep],MSwitch_Hex(join('#[ND]',@out)));
            }
            next;
        }
        next unless ($listed{$key}//0)==1;
        my $idx=$idx[0];
        my @f=split /#\[NF\]/,$raw[$idx],-1;
        my $old=$f[14];
        if($old!~/\A[0-9]+\z/){
            my $code=$old eq ''?'ZWEIG_ID_FEHLT':'ZWEIG_ID_FORMAT';
            for my $id($free,sort grep {!$ids{$_} && $_ ne '0'} keys %reserved){
                my @new=@f;$new[14]=$id;
                $branchEdit->($idx,\@new,$code,$key,'ID '.$old,'ID '.$id);
            }
        }
        my $dev=$key;$dev=~s/-AbsCmd\d+$//;
        next unless exists $defs{$dev} && ($defs{$dev}{TYPE}//'') eq 'dummy';
        my %set=map {my ($k,$v)=split /:/,$_,2;($k=>$v//'')} split /\s+/,AttrVal($dev,'setList','');
        for my $side(1,2){
            my ($cmd,$arg)=@f[$side,$side+2];
            next unless $cmd=~/^[\w.-]+$/ && $cmd ne 'no_action';
            my $unknown=!exists $set{$cmd};
            next if $unknown && (exists $set{state} || exists $set{'*'} || !grep {length} values %set);
            next if $unknown && $sameCase->($cmd,keys %set);
            for my $c($unknown?(sort keys %set):($cmd)){
                next unless $c=~/^[\w.-]+$/ && $c ne 'no_action';
                my $spec=$set{$c};my @values;
                if($spec=~/^[\w.-]+(?:,[\w.-]+)+$/){
                    @values=split /,/,$spec;
                    next if !$unknown && ($arg!~/^[\w.-]+$/ || (grep {$_ eq $arg} @values) || $sameCase->($arg,@values));
                }elsif($unknown && $spec eq 'noArg'){@values=('')}
                elsif($unknown && $spec=~/^(?:textField(?:-long)?|)$/){@values=($arg)}
                elsif($unknown && $spec=~/^slider,(-?[\d.]+),([\d.]+),(-?[\d.]+)$/){
                    my ($lo,$step,$hi)=($1,$2,$3);
                    next unless $step>0 && $arg=~/^-?\d+(?:\.\d+)?$/ && $arg>=$lo && $arg<=$hi;
                    my $x=($arg-$lo)/$step;next if abs($x-int($x+0.5))>0.000001;
                    @values=($arg);
                }else{next}
                for my $val(@values){
                    my @new=@f;@new[$side,$side+2]=($c,$val);
                    $branchEdit->($idx,\@new,$unknown?'COMMAND_UNKNOWN':'ARGUMENT_UNKNOWN',"$key CMD$side","$cmd $arg","$c $val");
                }
            }
        }
    }
    my %events;
    for my $i(0..$#routes){
        next unless $routes[$i]=~/^(.+?)=>(cmd[12] +ID +)(\d+)( .*)?$/;
        my ($event,$cmd,$id,$rest)=($1,$2,$3,$4//'');
        push @{$events{$event}},$i;
        next if $id eq '0' || $ids{$id};
        for my $target(@active){
            my @out=@routes;$out[$i]=$event.'=>'.$cmd.$target.$rest;
            $offer->('DISTRIBUTOR_ID_FEHLT','.Distributor','Event #'.($i+1),$routes[$i],$out[$i],join("\n",@out));
        }
    }
    for my $e(sort keys %events){
        my @idx=@{$events{$e}};next unless @idx>1;
        my %dup=map {$_=>1} @idx;
        for my $keep(@idx){
            my @out=map {$routes[$_]} grep {!$dup{$_}||$_==$keep} 0..$#routes;
            $offer->('DISTRIBUTOR_DOPPELT','.Distributor','Event #'.($keep+1),join("\n",@routes[@idx]),$routes[$keep],join("\n",@out));
        }
    }
    for my $i(1..5){
        my $key=".Trigger_time_$i";
        my @spec=split /\[NEXTTIMER\]/,($r->{$key}//''),-1;
        for my $j(0..$#spec){
            my $x=$spec[$j];$x=~s/#\[dp\]/:/g;
            next if $x=~/[{}\[\]\$]/;
            my @parts=split /\|/,$spec[$j],-1;
            my %fields;
            for my $k(0..$#parts){
                next unless $parts[$k]=~/^(TIME|RANDOM|REPEAT|WDAY|YEAR|CW|DATE|CDAY|CMONTH|ID|WEEK|WEEKEND|MDAY|ARG)=/;
                push @{$fields{$1}},$k;
            }
            my $offerTime=sub {
                my ($code,$label,@out)=@_;
                my @all=@spec;$all[$j]=join('|',@out);
                $offer->($code,$key,"$key #".($j+1)." $label",$spec[$j],$all[$j],join('[NEXTTIMER]',@all));
            };
            for my $field(sort keys %fields){
                my @idx=@{$fields{$field}};
                if(@idx>1){
                    my %dup=map {$_=>1} @idx;
                    for my $keep(@idx){
                        $offerTime->('TIMER_FELD_DOPPELT',$parts[$keep],map {$parts[$_]} grep {!$dup{$_} || $_==$keep} 0..$#parts);
                    }
                }elsif($field eq 'ID' && $parts[$idx[0]]=~/^ID=(.*)$/){
                    my $id=$1;
                    next if $id=~/^\d+$/ && ($i<3 || $id eq '0' || $ids{$id});
                    for my $target(@active){
                        my @out=@parts;$out[$idx[0]]="ID=$target";
                        $offerTime->($id=~/^\d+$/?'TIMER_ID_FEHLT':'TIMER_ID_FORMAT',"ID=$target",@out);
                    }
                }
            }
        }
    }
    my $sn='MSwitch_Snippet';
    my @blocks=split /(?=^\[Snippet:[^\]\r\n]+\]\r?$)/m,($a->{$sn}//'');
    my %snips;
    for my $i(0..$#blocks){push @{$snips{$1}},$i if $blocks[$i]=~/^\[Snippet:([^\]\r\n]+)\]\r?$/m}
    for my $id(sort keys %snips){
        my @idx=@{$snips{$id}};next unless @idx>1;
        my %dup=map {$_=>1} @idx;
        my $before=join('',@blocks[@idx]);
        for my $keep(@idx){
            my @out=map {$blocks[$_]} grep {!$dup{$_}||$_==$keep} 0..$#blocks;
            $offer->('SNIPPET_DOPPELT',$sn,"Snippet $id #".($keep+1),$before,$blocks[$keep],join('',@out));
        }
        my @out=@blocks;
        for my $k(@idx[1..$#idx]){ $out[$k]=~s/^\[Snippet:[^\]]+\]\r?\n?//;$out[$idx[0]].=$out[$k];$out[$k]='' }
        $out[$idx[0]].="\n" if $out[$idx[0]]!~/\n\z/ && grep {length $out[$_]} $idx[0]+1..$#out;
        $offer->('SNIPPET_DOPPELT',$sn,"Snippet $id +",$before,$out[$idx[0]],join('',@out));
    }
    my $gkey='MSwitch_Device_Groups';
    if(length($a->{$gkey}//'')){
        my $refs=$referenceText->($r,$a);
        my @lines=split /\n/,$a->{$gkey},-1;
        my %members;
        for(@lines){
            next if $_ eq '';
            return unless /^([\w.-]+)->(.+)$/ && !exists $members{$1};
            $members{$1}=$2;
        }
        for my $g(sort keys %members){
            next if $used->($refs,$g) || grep {$_ ne $g && $used->($members{$_},$g)} keys %members;
            my $new=join("\n",grep {!/^\Q$g\E->/} @lines);
            $new='' if $new!~/\S/;
            $offer->('GRUPPE_UNGENUTZT',$gkey,$g,"$g->$members{$g}",'−',$new);
        }
    }
};

my $discover=sub {
    my ($h,$r,$a,$sig,$db)=@_;
    my @list;my $n=$h->{NAME};
    $targetPlan->($h,$r,$a,$sig,undef,\@list);
    my $enabled=sub {!(($db->{memory}{$_[0]}||{})->{disabled})};
    @list=() unless $enabled->('target');
    my $key='.Device_Affected_Details_new';
    my $hex=$r->{$key}//'';
    my @rows=$hex=~/\A(?:[a-f0-9]{2})+\z/?split(/#\[ND\]/,MSwitch_Asc($hex),-1):();
    my (%listed,%found);
    ++$listed{$_} for split /,/,($r->{'.Device_Affected'}//'');
    for(@rows){my ($k)=split /#\[NF\]/; ++$found{$k} if defined $k}
    my ($testId,$testEntry)=$literalEntry->($db);
    my $offerLiteral=sub {
        my ($raw,$key,$label,$row,$col)=@_;
        return unless $testId && defined $raw;
        my $p=$parse->('testliteral',$raw) or return;
        my $out=$rewrite->('testliteral',$p,$testEntry->{steps}) or return;
        my ($new,$stored)=($out,$out);
        $stored=~s/ /#[sp]/g if $raw=~/#\[sp\]/;
        if($key eq '.Trigger_condition'){$new=MSwitch_Hex($stored)}
        else{
            my @copy=@rows;my @f=split /#\[NF\]/,$copy[$row],-1;
            $f[$col]=$stored;$copy[$row]=join('#[NF]',@f);
            $new=MSwitch_Hex(join('#[ND]',@copy));
        }
        push @list,{field=>'guided',code=>'TESTREGEL_BEDINGUNG',branch=>$label,before=>$unquote->($raw),after=>$out,
            editKey=>$key,changeHash=>$diagHash->($new),_value=>$new,rule=>$testId,source=>'learned',testLabel=>$testEntry->{testLabel},confidence=>$rank->($testEntry),evidence=>0};
    };
    my $trig=$r->{'.Trigger_condition'}//'';
    $offerLiteral->(MSwitch_Asc($trig),'.Trigger_condition','Triggerbedingung') if $testId && $trig=~/\A(?:[a-fA-F0-9]{2})+\z/;
    for my $i (0..$#rows){
        my @f=split /#\[NF\]/,$rows[$i],-1;
        if($testId && @f>=19 && @f<=23 && $f[0]=~/\A[\w.-]+\z/ && $f[0] ne 'no_device' && $f[14]=~/\A\d+\z/ && ($listed{$f[0]}//0)==1 && $found{$f[0]}==1){
            for my $cmd(1,2){$offerLiteral->($f[8+$cmd],$key,"$f[0] · ID $f[14] CMD$cmd",$i,8+$cmd)}
        }
        next unless @f==23 && $f[0]=~/\A([\w.-]+)-AbsCmd\d+\z/ && $f[14]=~/\A\d+\z/;
        my ($dev)=$f[0]=~/\A(.+)-AbsCmd/;
        next unless ($listed{$f[0]}//0)==1 && $found{$f[0]}==1;
        for my $cmd (1,2){
            my $offer=sub {
                my ($j,$kind,$code,$new,$rule,$evidence)=@_;
                return unless defined($new) && $new ne $f[$j] && $enabled->($kind) && length($new)<4096;
                my $v={field=>$kind,code=>$code,branch=>$f[0],id=>$f[14],cmd=>$cmd,before=>$f[$j],after=>$new,row=>$i,col=>$j};
                if ($rule){$v->{rule}=$rule;$v->{source}='learned';$v->{evidence}=$evidence}
                push @list,$v;
            };
            my $base=sub {
                my ($col,$field,$code,$pair)=@_;
                return unless $pair && $enabled->($pair->[0]);
                my $n=@list;
                $offer->($col,$field,$code,$pair->[1]);
                if(@list>$n){$list[-1]{rule}=$pair->[0];$list[-1]{source}='base'}
            };
            if($cmd==1){
                $base->(11,'delay','REPEAT_ANZAHL',scalar $baseFix->('count',$f[11]));
                $base->(12,'delay','REPEAT_ABSTAND_FORMAT',scalar $baseFix->('repeat',$f[12])) if $f[11]=~/\A[0-9]+\z/ && $f[11]>0;
            }
            my $cond=$f[8+$cmd];
            if($f[$cmd] ne '' && $f[$cmd] ne 'no_action'){
                if(!$mswLearningLabPath){
                    my $extra=$extraCondition->($cond,$h);
                    $base->(8+$cmd,'condition',$extra->{code},[$extra->{rule},$extra->{out}]) if $extra && defined $extra->{out};
                }
                my $issue=$fieldMistake->($cond);
                if(!$mswLearningLabPath && $issue && defined $issue->{out}){
                    $base->(8+$cmd,'condition',$issue->{code},[$issue->{rule},$issue->{out}]);
                }
                my $mix=$mixedLiteral->($cond);
                if(!$mswLearningLabPath && $mix && defined $mix->{out}){
                    $base->(8+$cmd,'condition','VERGLEICH_TYP',[$mix->{kind},$mix->{out}]);
                }
                my $eq=$literalEqual->($cond);
                if(!$mswLearningLabPath && $eq && $eq->[0]){
                    $base->(8+$cmd,'condition','VERGLEICH_FORMAT',[$eq->[2],$eq->[1]]);
                }
                my $p=$parse->('condition',$cond);
                if(!$mswLearningLabPath && $p && $p->[4] eq '=' && length($p->[0])==length($p->[6])){
                    my $txt=$p->[5]=~/^"/;
                    $p->[4]=$txt?'eq':'==';
                    $base->(8+$cmd,'condition','VERGLEICH_FORMAT',[$txt?'cmp_text':'cmp_num',$render->('condition',$p)]) unless $txt && $p->[3];
                }
                my ($mode,$raw)=@f[4+$cmd,6+$cmd];
                if($mode=~/\Aat/){$base->(6+$cmd,'delay','AT_FORMAT',scalar $baseFix->('clock',$raw))}
                if($mode=~/\Adelay[012]\z/ && length($raw)<=64 && !defined MSwitch_Delay_Duration($raw)){
                    my @existing=$ruleOptions->($raw,$mode);
                    $base->(6+$cmd,'delay','DELAY_FORMAT',scalar $baseFix->('duration',$raw)) unless @existing;
                }
            }
            if(length($cond)){
                $offer->(8+$cmd,'condition','BEDINGUNG_KLAMMERN',scalar $brackets->($cond));
                if($cond!~/[{}'"\$\\;]/ && length($cond)<1000){
                    while($cond=~/\[([\w.-]+):([\w.-]+)(?::[dts])?\]/g){
                        my ($d,$rd,$i1,$i2)=($1,$2,$-[1],$-[2]);
                        my $v=$cond;
                        if(!exists $defs{$d}){
                            my $new=$sameCase->($d,keys %defs);
                            next unless $new && exists(($defs{$new}{READINGS}||{})->{$rd});
                            substr($v,$i1,length($d))=$new;
                            $offer->(8+$cmd,'reference','DEVICE_FEHLT',$v);
                        }else{
                            next if $rd=~/\A(?:EVENT|EVTPART\d+|EVTFULL)\z/i;
                            my $new=$sameCase->($rd,keys %{$defs{$d}{READINGS}||{}});
                            next unless $new;
                            substr($v,$i2,length($rd))=$new;
                            $offer->(8+$cmd,'reading','READING_FEHLT',$v);
                        }
                    }
                }
            }
            next if $f[$cmd] eq '' || $f[$cmd] eq 'no_action';
            my $mode=$f[4+$cmd];my $delay=$f[6+$cmd];
            if($mode=~/^delay[012]$/ && length($delay)){
                $offer->(6+$cmd,'delay','DELAY_ZEIT',scalar $durationFix->($delay));
                my @opt=$ruleOptions->($delay,$mode);
                for my $o(@opt){
                    my $ex=scalar @{($db->{rules}{$o->[0]}||{})->{examples}||[]};
                    next unless $ex>=2 && $enabled->($o->[0]);
                    $offer->(6+$cmd,'delay','DELAY_FORMAT',$o->[1],$o->[0],$ex);
                    last;
                }
            }
            next unless exists $defs{$dev} && ($defs{$dev}{TYPE}//'') eq 'dummy' && length(AttrVal($dev,'setList',''));
            my %set=map {my ($k,$v)=split /:/,$_,2;($k=>$v//'')} split /\s+/,AttrVal($dev,'setList','');
            my $c=$f[$cmd];my $arg=$f[2+$cmd];
            my $new=$sameCase->($c,keys %set);
            $offer->($cmd,'command','COMMAND_CASE',$new) if $new;
            if(exists $set{$c} && $set{$c}=~/\A[\w.-]+(?:,[\w.-]+)+\z/){
                $offer->(2+$cmd,'argument','ARGUMENT_CASE',scalar $sameCase->($arg,split /,/,$set{$c}));
            }
        }
    }
    for my $i(1..5){
        my $k=".Trigger_time_$i";my $t=$r->{$k}//'';
        my $v=$timerFix->($t);
        push @list,{field=>'timer',branch=>$k,code=>'TIMER_IDENTISCH',before=>$t,after=>$v} if defined $v && $enabled->('timer') && !grep {length($r->{".Trigger_time_$_"}//'') && $_!=$i} 1..5;
    }
    if ($enabled->('storage') && ReadingsVal($n,'.Trigger_log','off') eq 'on') {
        my $v=$resources->($h);
        push @list,{field=>'storage',before=>'on',after=>'off',events=>$v->{events},bytes=>$v->{bytes}} if $canStop->($v);
    }
    $intelPlans->($db,$h,$r,\@list);
    $patternsFor->($db,$h,$r,\@list,undef);
    $groupPlans->($h,$r,$a,\@rows,\@list);
    $guided->($h,$r,$a,\@rows,\@list);
    if(my $cfg=MSwitch_ImportInfo($h,0)){
        if($cfg->{policy} eq 'confirm'){
            push @list,{field=>'guided',code=>'CONFIG_IMPORT_TEMPORAER',editKey=>'CFGFN',branch=>$n,
                before=>$cfg->{file},after=>$cfg->{root},changeHash=>$diagHash->($cfg->{stamp})};
        }
    }
    my %unique;
    @list=grep {my $v=$_;!defined($v->{col}) || !$unique{join('|',@$v{qw(row col after)})}++} reverse @list;
    @list=reverse @list;
    for my $v(@list){
        my $k=$v->{rule}||$v->{field};
        my $e=$db->{memory}{$k}||{};
        $v->{number}||=$numberFor->($k,$db,$v->{code});
        my $pendingValue=delete $v->{_value};
        my $id=$diagHash->(join("\0",$sig,$n,$h->{FUUID}//'',MSwitch_UI_JSON($v)));
        $v->{_value}=$pendingValue if defined $pendingValue;
        $v->{pick}=$id;
        $v->{previous}=1 if $v->{after} && (($e->{pairs}||{})->{$diagHash->($v->{before})}//'') eq $diagHash->($v->{after});
        $v->{rejected}=$e->{rejected}||0;
        $v->{confidence}//=int(100*(1+($e->{accepted}//0)-($e->{returned}//0))/(2+($e->{accepted}//0)+($e->{rejected}//0)));
        $v->{confidence}=0 if $v->{confidence}<0;
    }
    @list=sort {($main::b->{previous}//0)<=>($main::a->{previous}//0)||$main::b->{confidence}<=>$main::a->{confidence}} @list;
    return (\@list,\@rows);
};
$study=$discover;
$selectPlan=sub {
    my ($h,$r,$a,$sig,$pick,$menu,$summaryOnly)=@_;
    my $db=$storeNow->();
    local $mswRepairStore=$db;
    my ($list,$rows)=$discover->($h,$r,$a,$sig,$db);
    # Ausgangsbefund nur bei Bedarf. Der Schlüssel gilt ausschließlich in dieser Auswahl.
    my ($baseline,$fingerprint);
    my $original=sub {
        my $key=$diagHash->($sig//'');
        if (!$baseline || $fingerprint ne $key) {
            $baseline=[MSwitch_Diag_ConfigScan($h,$r,$a)];
            $fingerprint=$key;
        }
        return @$baseline;
    };
    return unless @$list;
    if($menu){
        my %seen;
        for my $v(@$list){
            next if $seen{$v->{pick}}++;
            push @$menu,{map {$_=>$v->{$_}//''} qw(number pick field branch cmd id code before after rule previous rejected confidence member testLabel)};
        }
    }
    for my $v(@$list){
        next if $pick && $pick ne $v->{pick};
        my $plan;
        if(($v->{editKey}//'') eq 'CFGFN'){
            $plan={kind=>'guided',sig=>$sig,hex=>$v->{changeHash},preview=>$v};
        }elsif($v->{field} eq 'guided'){
            my $key=$v->{editKey};
            my $new=delete $v->{_value};
            my (%rr,%aa);%rr=%$r;%aa=%$a;
            if($key=~/^MSwitch_/){
                if(length $new){$aa{$key}=$new}else{delete $aa{$key}}
            }else{$rr{$key}=$new}
            local $mswCheckAll=1;
            my (undef,$before)=$original->();
            my (undef,$after)=MSwitch_Diag_ConfigScan($h,\%rr,\%aa);
            my %diff;
            # R102 ist erst mit gültiger ID prüfbar. Nur am reparierten Zweig
            # darf dieser Hinweis neu erscheinen. Im Befund bleibt er sichtbar.
            my $fixId = $v->{code} =~ /\AZWEIG_ID_(?:FEHLT|FORMAT)\z/;
            for my $side ([$before,1],[$after,-1]) {
                for my $line (@{$side->[0]}) {
                    my ($sev,$code,$where)=split / \| /,$line,4;
                    next if $fixId && $sev eq 'HINWEIS' && $code eq 'MSW_INPUT_1542'
                        && ($where//'') =~ /\AZweig \Q$v->{branch}\E \(ID [^)]*\) CMD[12]\z/;
                    $diff{$code}+=$side->[1];
                }
            }
            next if grep {$diff{$_}<0 && $_ ne 'GRUPPE_UNGENUTZT'} keys %diff;
            next unless ($diff{$v->{code}}//0)>0 || $v->{code} eq 'ZWEIG_DOPPELT';
            $plan={kind=>'guided',sig=>$sig,hex=>$new,preview=>$v};
        }elsif($v->{field} eq 'group'){
            $plan={kind=>'group',sig=>$sig,uuid=>$h->{FUUID}//'',preview=>$v};
        }elsif($v->{field} eq 'target'){
            $plan=$targetPlan->($h,$r,$a,$sig,$v->{branch}) or next;
            $plan->{preview}{pick}=$v->{pick};
            $plan->{preview}{confidence}=$v->{confidence};
        }elsif($v->{field} eq 'storage'){
            $plan={kind=>'storage',sig=>$sig,hex=>'off',listHash=>$diagHash->(ReadingsVal($h->{NAME},'.Device_Events','')),uuid=>$h->{FUUID}//'',preview=>$v,events=>$v->{events},bytes=>$v->{bytes}};
        }else{
            my %next=%$r;
            my $timer=$v->{field} eq 'timer';
            my $key=$timer?$v->{branch}:'.Device_Affected_Details_new';
            if($timer){$next{$key}=$v->{after}}
            else{
                my @new=split /#\[ND\]/,pack('H*',$r->{$key}),-1;
                my @f=split /#\[NF\]/,$new[$v->{row}],-1;
                my $old=$f[$v->{col}];
                my $out=$v->{after};
                if(($v->{rule}//'')=~/^(?:R_|I_|cmp_)/ && $v->{field} eq 'condition'){
                    $out=~s/ /#[sp]/g if $old=~/#\[sp\]/;
                    $out=~s/:/#[dp]/g if $old=~/#\[dp\]/;
                    if($old=~/#\[EK[12]\]/){$out=~s/\(/#[EK1]/g;$out=~s/\)/#[EK2]/g}
                }
                $f[$v->{col}]=$out;
                $new[$v->{row}]=join('#[NF]',@f);
                $next{$key}=MSwitch_Hex(join('#[ND]',@new));
            }
            local $mswCheckAll=1;
            my ($before,$lines)=$original->();
            my ($after,$other)=MSwitch_Diag_ConfigScan($h,\%next,$a);
            my %delta;
            for(@$lines){++$delta{$_}}
            for(@$other){--$delta{$_}}
            if(($v->{rule}//'') eq 'cmp_literal_mixed' || (($v->{rule}//'') =~ /^cmp_literal_(?:num|text)$/ && $literalEqual->($v->{before}))){
                # Nur die bekannte Tautologie des festen Vergleichs zulassen.
                delete $delta{$_} for grep {/^WARNUNG \| BEDINGUNG_IMMER_WAHR \| / && $delta{$_}<0} keys %delta;
            }
            my @changed=grep {$delta{$_}} keys %delta;
            next unless @changed && (grep {index($_," | $v->{code} | ")>=0} @changed);
            next if grep {$delta{$_}<0 || (index($_," | $v->{code} | ")<0 && !(($v->{rule}//'')=~/^(?:R_|I_)/ && / \| (?:VERGLEICH_FORMAT|BEDINGUNG_KLAMMERN|READING_FEHLT|DEVICE_FEHLT) \| /))} @changed;
            $plan={kind=>$timer?'timer':'branch',sig=>$sig,hex=>$next{$key},preview=>$v};
        }
        return {preview=>{remaining=>scalar @$list,limited=>$v->{limited}}} if $summaryOnly;
        $plan->{preview}{number}=$v->{number};
        $plan->{preview}{remaining}=scalar @$list;
        return $plan;
    }
    return;
};
$api->{RepairPlan}=sub {return $selectPlan->(@_)};
$api->{Audit}=sub {
    my ($op,@args)=@_;
    if($op eq 'devPolicy'){return $devStatus->()}
    if($op eq 'viewerGate'){
        my $before=$viewerAccess->();
        return 0 unless $before->{ok} && $before->{experimental} && $before->{allowed}<=1;
        local $mswDevForcedDeny=1;
        return 0 if $viewerAccess->()->{allowed};
        local $mswDevForcedDeny=0;
        local $mswDevForcedMissing=1;
        return $viewerAccess->()->{allowed}?0:1;
    }
    if($op eq 'liveViewerGate'){
        my $before=$viewerAccess->();
        return 0 unless $before->{ok} && $before->{experimental} && defined($before->{liveAllowed}) && $before->{liveAllowed}<=1;
        local $mswDevForcedDeny=1;
        return 0 if $viewerAccess->()->{liveAllowed};
        local $mswDevForcedDeny=0;
        local $mswDevForcedMissing=1;
        return $viewerAccess->()->{liveAllowed}?0:1;
    }
    if($op eq 'devDenied' || $op eq 'devMissing'){
        local $mswDevForcedDeny=$op eq 'devDenied';
        local $mswDevForcedMissing=$op eq 'devMissing';
        my $d=$devStatus->();
        return !$d->{hardware} && !$d->{perl} && !$d->{demo} && !$perlMode->() && !eval {$intelManage->(1,'panel');1} && !eval {$manage->('testdemo','panel');1} && !eval {$manage->('perlmode','on');1}?1:0;
    }
    if($op eq 'intelProbe'){
        return 1 unless $devStatus->()->{perl};
        my $e=$getIntel->();my $p=$e->{derive}->($e->{demoData}->(),sub{'dummy'},$parse,1);
        return 0 unless @$p==2;
        for my $r(@$p){my $j=$e->{build}->($r,$parse);return 0 unless @{$j->{inputs}}>=7 && @{$j->{inputs}}==@{$j->{expected}}}
        return 1;
    }
    if($op eq 'fixtures'){
        return [] unless $learningOn->();
        my $db=$ruleRead->($rulePath->());
        return [map {my $e=$db->{patterns}{$_}; +{id=>$_,perl=>($perlMode->() && $e->{field} ne 'testliteral' && !($db->{memory}{$e->{field}}||{})->{disabled} && $rank->($e)>=75 && @{$e->{history}||[]}>=2 ? 1:0),map {my $key=$_; $key=>$e->{$key}} qw(input output field steps)}}
           grep {my $e=$db->{patterns}{$_};!$e->{disabled} && (!$e->{testLabel} || $devStatus->()->{demo}) && keys(%{$e->{proof}})>=2} sort keys %{$db->{patterns}||{}}];
    }
    if($op eq 'perlCancel'){return $dispatcher && $dispatcher->{cancel}->($args[0])}
    if($op eq 'perlReplay'){
        my $db=$ruleRead->($rulePath->());
        my $id=$args[0];
        my $e=$db->{patterns}{$id} or return 0;
        my $job=$compileRule->($id,$e) or return 0;
        return $perlEngine->{verify}->($job,$json)->{ok}?1:0 if $inChild;
        my $done=$args[1] or die 'callback required';
        return $submit->(sub {$perlEngine->{verify}->($job,$json)},sub {
            my ($test,$err)=@_;
            my $ok=eval {
                my $now=$ruleRead->($rulePath->());
                my $cur=$now->{patterns}{$id};
                my $check=$compileRule->($id,$cur);
                $check && $check->{digest} eq $job->{digest} && !($now->{memory}{$cur->{field}}||{})->{disabled} && $test && $test->{ok};
            };
            $done->($ok?1:0,$err);
        });
    }
    if($op eq 'replay'){
        my $ex=$args[0];
        return $rewrite->($ex->{field},scalar $parse->($ex->{field},$ex->{input}),$ex->{steps});
    }
    return $logic->(@args) if $op eq 'logic';
    return $baseFix->(@args) if $op eq 'baseFix';
    return $parse->(@args) if $op eq 'parse';
    return $rank->(@args) if $op eq 'rank';
    return $record->(@args) if $op eq 'record';
    return $finishPatterns->(@args) if $op eq 'finish';
    return $storeNow->() if $op eq 'database';
    if($op eq 'transform'){
        my ($k,$x,$y,$value)=@args;
        my $p=$parse->($k,$x);my $q=$parse->($k,$y);
        my $steps=$ops->($k,$p,$q) or return;
        return $rewrite->($k,scalar $parse->($k,$value),$steps);
    }
    return $brackets->(@args) if $op eq 'condition';
    return $durationFix->(@args) if $op eq 'delay';
    return $timerFix->(@args) if $op eq 'timer';
    return $sameCase->(@args) if $op eq 'case';
    return [$ruleOptions->(@args)] if $op eq 'options';
    return $cleanMemory->(@args) if $op eq 'clean';
    return $selectPlan->(@args) if $op eq 'choose';
    return $ruleObserve->(@args) if $op eq 'observe';

    return;
};

# Neu: Keine dauerhafte Vorschau. Auf jedem Weg den aktuellen Plan prüfen.
my $batchOptions=sub {
    my ($meta,$h,$r,$a,$sig)=@_;
    my @menu;
    delete @$meta{qw(options limited)};
    my $plan=$selectPlan->($h,$r,$a,$sig,'',\@menu,1) or return;
    my @short;
    for my $item (@menu) {
        push @short,{map {my $v=$item->{$_}//'';$_=>(length($v)>120?substr($v,0,119).'…':$v)} qw(number code field branch cmd member before after)};
        last if @short>=32;
    }
    $meta->{options}=\@short;
    $meta->{limited}=1 if $plan->{preview}{limited};
    return $plan;
};
$api->{BatchOptions}=$batchOptions;
# Nur ein exakt benanntes MSwitch aus dem abgeschlossenen Gesamttest.
$api->{BatchDelete}=sub {
    my ($config,$configName,undef,$n,$run,$op,$proof,$typed)=@_;
    my $b=$main::MSwitch_Diag_BatchLast;
    return unless $b && $b->{status} eq 'done' && defined($run) && $run eq $b->{runId}
            && $_[2] eq 'config2Delete' && $config==$defs{$configName}
        && defined($n) && $n=~/\A[A-Za-z0-9_.-]+\z/ && ($n ne $configName || $_[2] eq 'config2Delete') && exists $b->{rows}{$n};
    my $h=$defs{$n} or return;
    my $cl=$config->{CL} or return;
    return unless ($h->{TYPE}//'') eq 'MSwitch' && length($h->{FUUID}//'') && !MSwitch_ConfigAttr_IsConfig($h)
        && Authorized($cl,'cmd','delete') && Authorized($cl,'devicename',$n,1);
    return if MSwitch_Diag_OnceLocked() || MSwitch_Ext_Active('test') || ($data{MSwitch}{runningbackup}//'') eq 'ja'
        || $h->{helper}{mswRefreshBusy} || $h->{helper}{mswTestRun} || ($h->{helper}{mode}//'') eq 'absorb';
    return unless ($b->{batchIdentity}{$n}//'') eq $diagHash->($h->{FUUID});
    my @exact=devspec2array($n,$cl);
    return unless @exact==1 && $exact[0] eq $n;
    my $m=$b->{analysis}{$n}||{};
    my $disabled=$m->{disabled} && (AttrVal($n,'disable',0) eq '1' || IsDisabled($n));
    return unless $disabled || ($b->{rows}{$n}//'')=~/^(error|warning)$/ ||
        $b->{firstRuntimeError}{$n} || $b->{runtimeWarnings}{$n} ||
        (grep {($_->{severity}//'')=~/^(FEHLER|WARNUNG)$/} @{$m->{issues}||[]}) ||
        (grep {/^WARNUNG \|/} @{$m->{notes}||[]});
    my (undef,undef,$sig)=MSwitch_Diag_ConfigSnapshot($h);
    return unless defined $sig;
    my $stamp=$diagHash->(join("\0",$run,$n,$h->{FUUID},$sig));
    if(@_==6 && $op eq 'prepare'){
        my $token=$diagHash->(join("\0",$stamp,gettimeofday(),rand()));
        $config->{helper}{mswDeleteConfirm}=[$token,$stamp,time+90];
        return {proof=>$token};
    }
    return unless @_==8 && $op eq 'confirm' && $typed eq $n;
    my $ticket=delete $config->{helper}{mswDeleteConfirm};
    return unless $ticket && $proof eq $ticket->[0] && $stamp eq $ticket->[1] && time<=$ticket->[2];
    my $error=AnalyzeCommand($cl,"delete $n");
    return if length($error//'') || exists $defs{$n};
    for my $key(qw(rows analysis learning safeHits firstRuntimeError runtimeWarnings)){
        delete $b->{$key}{$n} if ref($b->{$key}) eq 'HASH';
    }
    if($MSwitch_Diag_OnceLast && $MSwitch_Diag_OnceLast->{device} eq $n){
        $MSwitch_Diag_OnceLast=undef;$MSwitch_Diag_Repair=undef;
    }
    return {ok=>1,device=>$n};
};

$api->{BatchFix}=sub {
    my ($h,$n,undef,$op,$proof,$choice)=@_;
    my $pick='';
    if(defined $op && $op=~s/^([0-9a-f]{64})-//){$pick=$1}
    my $b=$main::MSwitch_Diag_BatchLast;
    my $stale=MSwitch_UI_JSON({status=>'stale'});
    return $stale unless $b && ($b->{status}//'') eq 'done' && $n=~/\A[\w.-]+\z/
        && $n ne 'MSwitch_Config' && $defs{$n}==$h && $h->{TYPE} eq 'MSwitch'
        && ($b->{analysis}{$n}{repairs}//0)>0 && !MSwitch_Diag_OnceLocked()
        && !MSwitch_Ext_Active('test') && !$h->{helper}{mswTestRun}
        && ($data{MSwitch}{runningbackup}//'') ne 'ja' && !$h->{helper}{mswRefreshBusy}
        && ($h->{helper}{mode}//'') ne 'absorb';
    my ($r,$a,$sig)=MSwitch_Diag_ConfigSnapshot($h);
    my @menu;
    my $p=$selectPlan->($h,$r,$a,$sig,$pick,$op eq 'preview'?\@menu:undef) or return $stale;
    my $v=$p->{preview};
    # Wie der Gesamttest selbst ist die zentrale Vorschau vom Einzeldebug
    # unabhaengig. Nur BatchFix setzt central, nach Pruefung von Lauf und Beleg.
    my $group=($p->{kind}//'') eq 'group';
    my $target=$group || ($p->{kind}//'') eq 'target';
    my $stamp=sub {
        my ($action,$d)=@_;
        return $diagHash->(join("\0",$b->{runId}//"$b",$n,$h->{FUUID}//'',$sig,
            MSwitch_UI_JSON($v),$p->{listHash}//'',$p->{hex}//'',$action,$d//'',defined($d)?($defs{$d}{FUUID}//''):''));
    };
    if (@_==4 && $op eq 'preview'){
        my $out={status=>'preview',plan=>$v,device=>$n,menu=>\@menu};
        if ($target){
            my $list=$targetAction->($h,$r,$p,'options') or return $stale;
            $out->{choices}=$list->{choices};
            $out->{refs}=$list->{refs} if !$group;
            $out->{commands}=[@{$list->{fields}}[1..4]] unless $group;
            $out->{purgeProof}=$stamp->('purge') if $group;
            $_->{proof}=$stamp->('replace',$_->{name}) for @{$out->{choices}};
        }
        $out->{proof}=$stamp->($target?'remove':'apply');
        return MSwitch_UI_JSON($out);
    }
    if($op eq 'reject' && @_==5 && $proof eq $stamp->($target?'remove':'apply')){
        return MSwitch_UI_JSON({status=>$feedback->($v,$n,'rejected')?'rejected':'failed'});
    }
    return $stale unless ($target ? ((@_==5 && ($op eq 'remove' || ($group && $op eq 'purge'))) ||
        (@_==6 && $op eq 'replace' && exists $defs{$choice})) : (@_==5 && $op eq 'apply'))
        && $proof eq $stamp->($op,$choice);
    $p->{offered}=defined($choice)?{$choice=>($defs{$choice}{FUUID}//'')}:{} if $target;
    my $id='batchfix-'.substr($proof,0,16);
    my $rt=$b->{firstRuntimeError}{$n}?'error':$b->{runtimeWarnings}{$n}?'warning':'';
    local $MSwitch_Diag_Repair=$p;
    local $MSwitch_Diag_OnceLast={device=>$n,central=>1,runId=>$id,repair=>$v,report=>'',runtimeState=>$rt};
    my $result=MSwitch_Diag_Apply($h,$n,'diag8Apply',$id,($target?($op,defined($choice)?($choice):()):()));
    return $result unless length $MSwitch_Diag_OnceLast->{report};
    my $prev=$b->{analysis}{$n};
    my %meta=(history=>[@{$prev->{history}||[]},$MSwitch_Diag_OnceLast->{report}]);
    shift @{$meta{history}} while @{$meta{history}}>30;
    my ($rr,$aa,$ss)=MSwitch_Diag_ConfigSnapshot($h);
    my ($summary)=MSwitch_Diag_ConfigScan($h,$rr,$aa,undef,\%meta);
    if ($summary=~/FEHLER (\d+) \| WARNUNG (\d+)/) {
        my ($e,$w)=($1,$2);
        $meta{total}=$e+$w;
        my $next=$batchOptions->(\%meta,$h,$rr,$aa,$ss);
        $meta{repairs}=$next?$next->{preview}{remaining}:0;
        $meta{limited}=1 if $next && $next->{preview}{limited};
        $b->{rows}{$n}=$e || $rt eq 'error'?'error':$w || $rt?'warning':'ok';
    } else {$b->{rows}{$n}='unknown'}
    $b->{analysis}{$n}=\%meta;
    return MSwitch_UI_JSON({device=>$n,status=>'applied',entry=>$meta{history}[-1]});
};

$api->{Choose}=sub {
    my ($h,$n,undef,$id,$pick)=@_;
    my $last=$MSwitch_Diag_OnceLast;
    my $bad=MSwitch_UI_JSON({status=>'stale'});
    return $bad unless $last && $last->{device} eq $n && $last->{runId} eq $id && $last->{repair} && $MSwitch_Diag_Repair
      && !MSwitch_Diag_OnceLocked() && !MSwitch_Ext_Active('test') && $defs{$n}==$h && MSwitch_Diag_OnceEligible($n);
    my ($r,$a,$sig)=MSwitch_Diag_ConfigSnapshot($h);
    return $bad unless $sig eq $MSwitch_Diag_Repair->{sig};
    my @menu;
    if($pick eq 'reject'){
        return MSwitch_UI_JSON({status=>$feedback->($last->{repair},$n,'rejected')?'rejected':'failed'});
    }
    my $p=$selectPlan->($h,$r,$a,$sig,$pick eq 'list'?'':$pick,\@menu) or return $bad;
    return MSwitch_UI_JSON({menu=>\@menu,status=>'list'}) if $pick eq 'list';
    $p->{step}=$MSwitch_Diag_Repair->{step}//0;
    $p->{preview}{token}=$id.'.pick'.$pick;
    $MSwitch_Diag_Repair=$p;
    $last->{repair}=$p->{preview};
    return MSwitch_UI_JSON({status=>'preview',repair=>$last->{repair}});
};

$api->{SupportReceipt}=sub {
    my ($r,$type,$source,$events,$origin)=@_;
    my $now=gettimeofday();
    return unless $MSwitch_Diag_OnceRun && $MSwitch_Diag_OnceRun==$r && $r->{support} && $r->{phase} eq 'observe' && !$r->{finishing} && $now<$r->{until} && @$events;
    my $name=$r->{device};
    if (!$r->{observeStarted}) {
        RemoveInternalTimer($r->{token});
        $r->{observeStarted}=$now;
        $r->{until}=$now+$r->{duration};
        InternalTimer($r->{until},'MSwitch_Diag_OnceFinish',$r->{token},0);
        $r->{process}=$process->();
        $r->{startView}{$name}=$resources->($defs{$name});
        MSwitch_LOG($name,8,sprintf('SUPPORT-LAUFZEIT START | erster Ausloeser | nach %.2f s Wartezeit | %s Sekunden',$now-$r->{armedAt},$r->{duration}));
    }
    $r->{learnObserved}{$name}=1 if $learningOn->();
    my $clean=sub {
        my $v=MSwitch_UI_MaskCsrf(shift//'');
        $v=~s/[\x00-\x1f\x7f]+/ /g;
        $v=~s/\b(?:password|passwd|passwort|secret|token|api[_-]?key|authorization|cookie|bearer)\b.*/[vertraulich]/ig;
        return length($v)>300?substr($v,0,297).'...':$v;
    };
    my $stamp=POSIX::strftime('%H:%M:%S',CORE::localtime($now));
    my $safeSource=$clean->($source);
    for my $event (@$events) {
        next unless defined($event) && length($event);
        my $seq=++$r->{supportTriggerCount};
        my $rec={seq=>$seq,time=>$stamp,type=>$type,source=>$safeSource,text=>$clean->($event),call=>$origin};
        push @{$r->{supportTriggers}},$rec;
        shift @{$r->{supportTriggers}} while @{$r->{supportTriggers}}>50;
        # The report keeps the bounded original incoming event log, irrespective of filtering.
        MSwitch_LOG($name,8,"SUPPORT-AUSLOESER | $seq | $type | $safeSource | ".$rec->{text});
    }
};
$api->{OnceCapture}=sub {
    # Vorher: MSwitch_Diag_OnceCapture
    my ($name,$entry)=@_;
    my $r=$MSwitch_Diag_OnceRun or return;
    return unless $name eq $r->{device};
    return if $r->{support} && $r->{phase} eq 'observe' && !MSwitch_Diag_SupportScope($name);
    $r->{runtimeEntries}++ if $r->{phase} eq 'observe';
    my $len=length($entry)+1;
    my $remain=$MSwitch_Diag_OnceLimit-$r->{chars};
    if ($remain >= $len && @{$r->{lines}}<8192) {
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
    return unless $run->{phase} eq 'observe' && gettimeofday()<$run->{until};
    return if $run->{support} && !MSwitch_Diag_SupportScope($name);
    return unless $run->{batch} ? exists $run->{batch}{$name}
        : ($run->{device} eq $name && $run->{phase} eq 'observe');
    my $reading=($defs{$name}{READINGS}||{})->{$rd};
    return if ref($reading) eq 'HASH' && defined $reading->{VAL};
    my $warning="WARNUNG | LAUFZEITREADING_FEHLT | $name:$rd fehlt beim Zugriff ($context)";
    return if $run->{missingEvent}{$name}{$rd};
    $run->{missingEvent}{$name}{$rd}=$warning;
    $run->{learnObserved}{$name}=1 if $learningOn->() && $run->{phase} eq 'observe';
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
    my $now=gettimeofday();
    return unless $r->{phase} eq 'observe' && $now<$r->{until};
    return if $r->{support} && !MSwitch_Diag_SupportScope($name);
    $r->{learnObserved}{$name}=1 if $learningOn->();
    my $elapsed=$now-$r->{observeStarted};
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
    return {} unless $learningOn->();
    my ($observations,$stats)=@_;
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
    my $previousPayload;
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
        $previousPayload=$buf;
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
            if (($e->{cause}//'')=~/\A[0-9a-f]{64}\z/ && ($e->{same}//'')=~/\A\d{1,5}\z/ && $e->{same}<=$e->{runs}){
                $store->{devices}{$key}{cause}=$e->{cause};
                $store->{devices}{$key}{same}=0+$e->{same};
            }
            if (($e->{shape}//'')=~/\A\d{1,2}\z/){$store->{devices}{$key}{shape}=0+$e->{shape}}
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
        my @lines;
        if (my $incident=$o->{incident}) {
            my $first=$incident->{first}||{};
            my ($dev,$rd)=split /:/,($first->{event}//''),3;
            my $fingerprint=$diagHash->(join("\0",$first->{source}//'', $dev//'', $rd//'', $first->{reason}//''));
            $e->{same}=($e->{cause}//'') eq $fingerprint ? ($e->{same}//0)+1 : 1;
            $e->{cause}=$fingerprint;
            $e->{same}=$e->{runs} if $e->{same}>$e->{runs};
            push @lines,"HINWEIS | LAUFZEIT_WIEDERHOLT | Gleiche Quelle und Fehlermeldung in $e->{same} Testläufen. Auslöser und Meldung vergleichen." if $e->{same}>=2;
        }
        if(my $shape=$o->{shape}){
            $e->{shape}=($e->{shape}//0)|$shape;
            push @lines,"HINWEIS | EVENT_STRUKTUR | Unterschiedlich viele Eventteile beobachtet. EVTPART vor Zugriff prüfen." if ($e->{shape}&($e->{shape}-1)) && keys %{$e->{missing}};
        }
        if ($stats) {
            $stats->{$name}={runs=>$e->{runs},errorRuns=>$e->{errorRuns}};
        } else {
            push @lines,"LERNSTATISTIK | $e->{runs} beobachtete Tests seit gleicher Konfiguration, $e->{errorRuns} mit Laufzeitfehler.";
        }
        for my $rd (sort keys %{$e->{missing}}) {
            push @lines,"HINWEIS | WIEDERKEHRENDES_READING | $rd fehlte in $e->{missing}{$rd} Tests; Eventformat bzw. Initialisierung pruefen." if $e->{missing}{$rd}>=2;
        }
        $result{$name}=\@lines;
    }
    my @keys=sort {$store->{devices}{$b}{last}<=>$store->{devices}{$a}{last} || $a cmp $b} keys %{$store->{devices}};
    if (@keys>$maxDevices) { delete $store->{devices}{$_} for @keys[$maxDevices..$#keys]; }
    my $payload=$json->encode($store);
    return \%result if defined($previousPayload) && $previousPayload eq $payload;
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

# Neu: Beide Prüfarten starten die Beobachtungszeit erst nach dem Scan.
my $waitForProofs=sub {
    my ($r,$resume)=@_;
    return 0 unless $r->{perlTasks} && grep {length} values %{$r->{perlTasks}};
    InternalTimer(gettimeofday()+0.06,sub {
        return unless $MSwitch_Diag_OnceRun && $MSwitch_Diag_OnceRun==$r && !$r->{finishing};
        eval {$resume->();1} or MSwitch_Diag_OnceAbort('Perl');
    },$r,0);
    return 1;
};
my $continueScan=sub {
    my ($r)=@_;
    return unless $MSwitch_Diag_OnceRun && $MSwitch_Diag_OnceRun==$r;
    RemoveInternalTimer($r->{token});
    if ($r->{scanOnly}) {
        $r->{until}=gettimeofday();
        MSwitch_Diag_OnceFinish($r->{token});
        return;
    }
    if ($r->{support}) {
        $r->{armedAt}=gettimeofday();
        $r->{until}=$r->{armedAt}+3600; # Schutz vor unbegrenzt gesperrter Konfiguration
    } else {
        $r->{observeStarted}=gettimeofday();
        $r->{until}=$r->{observeStarted}+$r->{duration};
    }
    $r->{phase}='observe';
    InternalTimer($r->{until},'MSwitch_Diag_OnceFinish',$r->{token},0);
    MSwitch_Diag_OncePush();
};

my $afterScan=sub {
    my ($r)=@_;
    return $continueScan->($r) unless $r->{bootStatus};
    return unless $MSwitch_Diag_OnceRun && $MSwitch_Diag_OnceRun==$r && !$r->{finishing};
    $r->{bootStatus}='läuft'; $r->{phase}='boot';
    RemoveInternalTimer($r->{token});
    $r->{until}=gettimeofday()+90;
    InternalTimer($r->{until},'MSwitch_Diag_OnceFinish',$r->{token},0);
    my $ok=eval {
        $r->{bootJob}=MSwitch_Test_Boot(sub {
            my ($status,$text)=@_;
            delete $r->{bootJob};
            return unless $MSwitch_Diag_OnceRun && $MSwitch_Diag_OnceRun==$r && !$r->{finishing};
            $r->{bootStatus}="$status – $text";
            Log3('MSwitch_Config',$status eq 'PASS'?3:1,"MSwitch T6017 $r->{bootStatus}");
            eval {$continueScan->($r);1} or MSwitch_Diag_OnceAbort('Startprüfung: Fortsetzung fehlgeschlagen');
        });
        1;
    };
    if (!$ok) { $r->{bootStatus}='FAIL – Start nicht möglich'; $continueScan->($r); }
};
$api->{BatchStep}=sub {
    # Vorher: neu
    my ($token)=@_;
    my $r=$MSwitch_Diag_OnceRun or return;
    return unless $r->{batch} && $token == $r->{stepToken};
    # Vorher: zeitlich gestreckter Scan. Kurze Arbeitspakete geben FHEM die Kontrolle zurueck.
    return unless $r->{phase} eq 'batch';
    my $end=gettimeofday()+0.012;
    local $mswBatchStepCache={};
    my $target=$r->{index}+12;
    while ($r->{index}<@{$r->{names}} && gettimeofday()<$r->{until}) {
        my $n=$r->{names}[$r->{index}++];
        my $state=eval {
            my $h=$defs{$n};
            die unless $h && $h->{TYPE} eq 'MSwitch';
            my ($snapshot,$attrs,$signature)=MSwitch_Diag_ConfigSnapshot($h);
            $r->{batchIdentity}{$n}=$diagHash->($h->{FUUID}) if $h->{FUUID};
            $r->{learnSig}{$n}=$diagHash->($signature) if $learningOn->();
            my %meta;
            local $mswScanCache={name=>$n,snapshot=>$snapshot,attrs=>$attrs};
            my $base=$mswScanCache->{base}=$r->{startView}{$n}=$resources->($h);
            my ($summary,$initial)=MSwitch_Diag_ConfigScan($h,$snapshot,$attrs,undef,\%meta);
            $mswScanCache->{baseline}=[$summary,$initial];
            $mswScanCache->{signature}=$diagHash->($signature);
            die unless $summary =~ /FEHLER (\d+) \| WARNUNG (\d+)/;
            my ($errors,$warnings)=($1,$2);
            if ($errors || $warnings || $meta{review}) {
                $meta{total}=$errors+$warnings;
                $meta{repairs}=0;
                if ($errors || $warnings || $meta{review} || $canStop->($base)) {
                    # Count only. Never retain a plan, token or changed configuration.
                    my $plan=eval { $batchOptions->(\%meta,$h,$snapshot,$attrs,$signature) };
                    if ($@) { delete $meta{repairs}; }
                    elsif ($plan) {
                        $meta{repairs}=$plan->{preview}{remaining};
                        $meta{limited}=1 if $plan->{preview}{limited};
                    }
                }
            }
            my $messages=eval {$ruleObserve->($h,$snapshot,$attrs,$signature)};
            if($@){push @{$meta{notes}},'WARNUNG | LERNREGELN | Regelspeicher nicht verfügbar.'}
            elsif(@$messages){
                push @{$meta{notes}},@$messages;
                my $new=$batchOptions->(\%meta,$h,$snapshot,$attrs,$signature);
                $meta{repairs}=$new?$new->{preview}{remaining}:0;
            }
            $r->{analysis}{$n}=\%meta if %meta;
            $errors ? 'error' : $warnings ? 'warning' : 'ok';
        };
        $state='warning' if ($state//'') eq 'ok' && $r->{missingEvent}{$n};
        $r->{batch}{$n}=$state || 'unknown' unless $r->{batch}{$n} eq 'error';
        if($r->{perlTasks} && grep {length} values %{$r->{perlTasks}}){
            my $resume=sub {
                my ($again)=@_;
                return if $waitForProofs->($r,sub {$again->($again)});
                my $h=$defs{$n} or die 'gone';
                my $plan=$batchOptions->($r->{analysis}{$n}//={},$h,MSwitch_Diag_ConfigSnapshot($h));
                $r->{analysis}{$n}{repairs}=$plan?$plan->{preview}{remaining}:0;
                MSwitch_Diag_BatchStep($token);
            };
            $resume->($resume);
            return;
        }
        last if $r->{index}>=$target || gettimeofday()>=$end;
    }
    if ($r->{index}<@{$r->{names}} && gettimeofday()<$r->{until}) {
        InternalTimer(gettimeofday()+0.02,'MSwitch_Diag_BatchStep',$token,0);
    } elsif ($r->{index} == @{$r->{names}}) {
        $afterScan->($r);
    }
};

$api->{OnceStart}=sub {
    # Vorher: MSwitch_Diag_OnceStart
    my ($h,$batch,$seconds,$jumpOnce,$support)=@_;
    my $name=$h->{NAME};
    return MSwitch_Diag_OnceStatus($name) if MSwitch_Diag_OnceLocked();
    return {device=>$name,status=>'error',error=>'MSwitch_Debug 2/3 erforderlich.'}
        unless $batch || MSwitch_Diag_OnceEligible($name);
    return {device=>$name,status=>'error',error=>'Nicht waehrend eines allgemeinen Testlaufs oder Backups starten.'}
        if ($data{MSwitch}{runningbackup}//'') eq 'ja' || grep {
            ($defs{$_}{TYPE}//'') eq 'MSwitch' && ($defs{$_}{helper}{mswTestRun} || $defs{$_}{helper}{mswRefreshBusy}
                || ($defs{$_}{helper}{mode}//'') eq 'absorb')
        } keys %defs;
    my $boot=$batch && defined($seconds) && $seconds=~s/-boot\z//;
    my $only=defined($seconds) && $seconds eq 'scan';
    my $duration=$only ? 0 : defined($seconds) ? $seconds : MSwitch_Diag_OnceWindow();
    return {device=>$name,status=>'error',error=>'Diagnosedauer in ganzen Sekunden von 60 bis 86400 angeben.'} unless $only || $duration =~ /\A[0-9]{2,5}\z/ && $duration>=60 && $duration<=86400;
    return {device=>$name,status=>'error',error=>MSwitch_Config_String('c1152')} if $support && ($only || $duration<100 || $duration>3600);
    $duration=0+$duration;
    my $now=gettimeofday();
    my $id='diag8-'.sprintf('%.6f',$now).'-'.(++$MSwitch_Diag_OnceSerial);
    my $run={support=>$support,process=>$process->(),device=>$name,id=>$id,token=>[$id],started=>$now,until=>$now+600,scanOnly=>$only?1:0,duration=>$duration,
        jumpOnce=>$jumpOnce?1:0,level=>'8',phase=>'setup',lines=>[],chars=>0,omitted=>0,blocked=>{},runtimeEntries=>0,fileErrors=>0};
    if ($batch) {
        my @names=sort grep { ($defs{$_}{TYPE}//'') eq 'MSwitch' && !MSwitch_ConfigAttr_IsConfig($defs{$_}) } keys %defs;
        return {status=>'error',error=>'Keine MSwitch-Devices vorhanden.'} unless @names;
        $run->{analysis}={};
        $run->{batch}={map {$_=>'pending'} @names};
        $run->{firstRuntimeError}={};
        $run->{names}=\@names;
        $run->{index}=0;
        $run->{bootStatus}='vorgemerkt' if $boot;
        $run->{phase}='batch';
        $run->{stepToken}=[$id,'batch'];
        $MSwitch_Diag_OnceRun=$run;
        eval {
            InternalTimer($run->{until},'MSwitch_Diag_OnceFinish',$run->{token},0);
            MSwitch_Diag_SafeScan($run) if defined &MSwitch_Diag_SafeScan;
            MSwitch_Diag_BatchStep($run->{stepToken});
            MSwitch_Diag_OncePush() if $MSwitch_Diag_OnceRun && $run->{phase} eq 'batch';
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
        my $mode=$only?'Nur Geräteprüfung':"Laufzeitbeobachtung $duration Sekunden";
        MSwitch_LOG($name,8,"EINMALDIAGNOSE START | $id | $mode | Device $name | Logstufe $run->{level} | Konfigurationspruefung | MSwitch-Bedienung gesperrt");
        my $text=MSwitch_Diag_ConfigMaybe($name,undef,1,'Einmaldiagnose Start');
        die 'Konfigurationspruefung nicht ausgefuehrt' unless defined($text);
        my $proceed=sub {
            my ($again)=@_;
            return if $waitForProofs->($run,sub {$again->($again)});
            if($run->{perlTasks}){
                $run->{candidate}=MSwitch_Diag_RepairPlan($h,MSwitch_Diag_ConfigSnapshot($h));
                if($run->{candidate}){
                    $run->{footer}=~s/\nKorrekturvorschläge: [^\n]+//;
                    $run->{footer}.="\nKorrekturvorschläge: ".$run->{candidate}{preview}{remaining};
                }
            }
            MSwitch_LOG($name,8,$support?'SUPPORT-BEREIT | Warte auf ersten Ausloeser | Zeitmessung noch nicht gestartet | Bedienung freigegeben | MSwitch-Konfiguration gesperrt':'LAUFZEITBEOBACHTUNG | Bedienung freigegeben | MSwitch-Konfiguration gesperrt') unless $only;
            $afterScan->($run);
        };
        $proceed->($proceed);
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
    if (!$r->{manual} && !$r->{abort} && gettimeofday() < $r->{until}-($r->{support}?0:0.02)) {
        InternalTimer($r->{until},'MSwitch_Diag_OnceFinish',$token,0);
        return;
    }
    if (my $job=delete $r->{bootJob}) {
        $job->{cancel}=1; delete $job->{done};
        $r->{abort}//='Startprüfung abgebrochen oder Zeitlimit erreicht';
    }
    $r->{bootStatus}='abgebrochen' if ($r->{bootStatus}//'') =~ /^(vorgemerkt|läuft)$/;
    $r->{abort}//='Zeitüberschreitung bei der Geräteprüfung' if $r->{phase} eq 'batch' && $r->{index}<@{$r->{names}};
    $r->{abort}//='Kein Ausloeser innerhalb einer Stunde; Supporttest nicht gestartet' if $r->{support} && !$r->{observeStarted} && !$r->{manual};
    $r->{finishing}=1;
    if($dispatcher && ($r->{manual} || $r->{abort})){
        $dispatcher->{cancel}->($_) for @{$r->{perlAuto}||[]};
    }
    if($dispatcher && $r->{perlTasks}){
        $dispatcher->{cancel}->($_) for grep {length} values %{delete $r->{perlTasks}};
    }
    eval {$finishPatterns->($r);1} or Log3('MSwitch',2,'MSwitch Level 8: rule feedback failed');
    if ($r->{batch}) {
        eval { RemoveInternalTimer($_) } for ($r->{stepToken},$token);
        for (values %{$r->{batch}}) { $_='unknown' if $_ eq 'pending'; }
        MSwitch_Diag_SafeScan($r) if defined &MSwitch_Diag_SafeScan;
        if ($learningOn->() && !$r->{abort} && !$r->{manual} && !$r->{captureFailed}) {
            my $learnOk=eval {
                my %obs;
                for my $n (keys %{$r->{learnObserved}||{}}) {
                    next unless $r->{learnSig}{$n} && $defs{$n} && ($r->{batch}{$n}//'') =~ /\A(?:ok|warning|error)\z/;
                    my (undef,undef,$signature)=MSwitch_Diag_ConfigSnapshot($defs{$n});
                    next unless $diagHash->($signature) eq $r->{learnSig}{$n};
                    $obs{$n}={signature=>$r->{learnSig}{$n},error=>!!$r->{firstRuntimeError}{$n},incident=>$r->{firstRuntimeError}{$n},shape=>$r->{shape}{$n},missing=>$r->{missingEvent}{$n}||{}};
                }
                my %stats;
                my $result=$learnUpdate->(\%obs,\%stats);
                $r->{learning}=\%stats;
                for my $n (keys %$result) {
                    push @{$r->{analysis}{$n}{notes}},@{$result->{$n}} if @{$result->{$n}};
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
                        if ($canStop->($v)!=$canStop->($base)) {
                            my @items=grep {$_->{field} ne 'storage'} @{$meta->{options}||[]};
                            push @items,{number=>'R007',field=>'storage',code=>'EVENTLISTE_GROSS',branch=>'.Trigger_log'} if $canStop->($v);
                            $meta->{options}=\@items;
                        }
                    }
                } else {delete $meta->{repairs}}
            }
            1;
        } or $r->{abort}//='Ressourcenvergleich unvollstaendig';
        for my $n (keys %{$r->{batch}}) {
            # Auch eine schon wieder aufgehobene Sperre gehört in den Abschlussbericht.
            if (my $hits=$r->{safeDetails}{$n}) {
                my $meta=$r->{analysis}{$n}//={};
                for my $stage (sort keys %$hits) {
                    my $issue=$hits->{$stage};
                    next if grep {$_->{code} eq $issue->{code}} @{$meta->{issues}||[]};
                    unshift @{$meta->{issues}},$issue;
                    ++$meta->{total};
                }
                $r->{batch}{$n}='error';
            }
            my $state=$r->{batch}{$n};
            next if $state eq 'ok' && ($r->{abort} || $r->{captureFailed});
            $defs{$n}{helper}{mswKnownRuntime}=$r->{firstRuntimeError}{$n}?'error':$r->{missingEvent}{$n}?'warning':'' if exists $defs{$n};
            MSwitch_Diag_Known($n,$state);
        }
        my $batchEnd=gettimeofday();
        $main::MSwitch_Diag_BatchLast={started=>$r->{started},finished=>$batchEnd,
            observeStarted=>$r->{observeStarted},duration=>$r->{duration},events=>0+($r->{batchEvents}//0),
            checked=>$r->{index},total=>scalar(@{$r->{names}}),
            observed=>$r->{observeStarted}?int($batchEnd-$r->{observeStarted}+0.5):0,
            elapsed=>int($batchEnd-$r->{started}+0.5),bootStatus=>$r->{bootStatus},batchIdentity=>$r->{batchIdentity},scanOnly=>$r->{scanOnly},learning=>$r->{learning}||{},runId=>$r->{id},runtimeWarnings=>{map {$_=>1} keys %{$r->{missingEvent}||{}}},process=>$processText->($r),status=>$r->{abort}?'aborted':'done',rows=>$r->{batch},safeHits=>$r->{safeHits}||{},analysis=>$r->{analysis},firstRuntimeError=>$r->{firstRuntimeError}};
        $MSwitch_Diag_OnceRun=undef;
        MSwitch_Ext_Touch('diag');
        eval {$intelManage->(0,'auto');1} if $r->{intelEvidenceChanged} && !$r->{abort} && !$r->{manual} && $perlMode->();
        MSwitch_Diag_OncePush();
        return;
    }
    $r->{phase}='finish';
    my $name=$r->{device};
    my $h=$defs{$name};
    my $finishTime=gettimeofday();
    my $elapsed=sprintf('%.2f',$finishTime-$r->{started});
    my $observed=$r->{observeStarted} ? $finishTime-$r->{observeStarted} : 0;
    $observed=0 if $observed<0;
    my $end="EINMALDIAGNOSE ENDE | $r->{id} | Dauer $elapsed s | Laufzeiteintraege $r->{runtimeEntries}";
    $end.=" | MANUELL BEENDET" if $r->{manual};
    $end.=sprintf(" | SUPPORTBEOBACHTUNG %s | %.2f von %s s",
        $r->{supportFinishedEarly} ? 'VORZEITIG REGULAER BEENDET' : $r->{manual} || $r->{abort} ? 'UNTERBROCHEN' : 'ABGESCHLOSSEN',
        $observed,$r->{duration}) if $r->{support};
    $end.=sprintf(" | Empfangene Ausloeser %d | Wartezeit %.2f s",
        $r->{supportTriggerCount}//0,($r->{observeStarted}||$finishTime)-($r->{armedAt}||$finishTime)) if $r->{support};
    $end.=" | HINWEIS: Aufrufzuordnung begrenzt; weitere nicht eindeutig zuordenbare Folgeaufrufe ausgelassen" if $r->{supportOriginLimit};
    $end.=" | ABBRUCH: $r->{abort}" if $r->{abort};
    $end.=" | Laufzeitbeobachtung nicht durchgeführt" if $r->{scanOnly};
    $end.=" | Kein protokollierter Laufzeitaufruf im Zeitfenster; nur statischer Befund." unless $r->{runtimeEntries} || $r->{scanOnly};
    $end.="\n  Gesperrte Zugriffe: ".join(', ',map { "$_=$r->{blocked}{$_}" } sort keys %{$r->{blocked}}) if keys %{$r->{blocked}};
    my $ok=eval {
        $end.=$runtimeSummary->($r) unless $r->{scanOnly};
        if (my $hits=$r->{safeDetails}{$name}) {
            for my $stage (sort keys %$hits) {
                my $issue=$hits->{$stage};
                next if grep {$_->{code} eq $issue->{code}} @{$r->{findings}||[]};
                push @{$r->{findings}},{%$issue,message=>$issue->{cause}};
                $end.="\nFEHLER | ".join(' | ',@$issue{qw(code where cause tip)});
            }
        }
        if (my $missing=$r->{missingEvent}{$name}) {
            $end.="\n\n  WARNUNGEN BEIM LESEN\n  ".join("\n  ",map { $missing->{$_} } sort keys %$missing);
        }
        if (ref($h) eq 'HASH' && ($h->{TYPE}//'') eq 'MSwitch') {
            my ($currentR,$currentA,$s)=MSwitch_Diag_ConfigSnapshot($h);
            if (!defined($r->{signature}) || $s ne $r->{signature}) {
                MSwitch_LOG($name,8,'WARNUNG | Konfiguration waehrend Diagnose geaendert (z.B. native Schutzfunktion oder FHEM-Kern); Ergebnis eingeschraenkt.');
                MSwitch_Diag_ConfigMaybe($name,undef,1,'Einmaldiagnose Ende');
            }
            if ($learningOn->() && !$r->{abort} && !$r->{manual} && !$r->{captureFailed} && ($r->{learnObserved}{$name} || $r->{firstRuntimeError}{$name} || $r->{missingEvent}{$name})
                    && defined($r->{signature}) && $s eq $r->{signature}) {
                my $learnOk=eval {
                    my $result=$learnUpdate->({$name=>{signature=>$diagHash->($s),error=>!!$r->{firstRuntimeError}{$name},incident=>$r->{firstRuntimeError}{$name},shape=>$r->{shape}{$name},missing=>$r->{missingEvent}{$name}||{}}});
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
    eval {$intelManage->(0,'auto');1} if $r->{intelEvidenceChanged} && !$r->{abort} && !$r->{manual} && $perlMode->();
    my $viewerVersion=$data{MSwitch}{version}//'?';
    my $report="# MSwitch $viewerVersion | Level 8 | Device $name | $r->{id} | $elapsed s\n".join("\n",@{$r->{lines}})."\n";
    if ($r->{omitted}) {
        $report.="\nHINWEIS: Berichtgroesse begrenzt; $r->{omitted} Eintraege ausgelassen. Vollstaendiges Device-Debuglog pruefen.\n";
        $report.="$end\n" if index($report,$end)<0;
    }
    $report.="\nWARNUNG: $r->{fileErrors} Fehler beim Schreiben des Device-Logs; Download enthaelt verfuegbare Eintraege.\n" if $r->{fileErrors};
    $report.="\nABBRUCH: $r->{abort}\n" if $r->{abort};
    $report=MSwitch_UI_MaskCsrf($report);
    my $runtimeState=$r->{safeHits}{$name} || $r->{firstRuntimeError}{$name}?'error':$r->{missingEvent}{$name}?'warning':'';
    my $state=$runtimeState eq 'error' || ($r->{knownScan}//'') eq 'error'?'error':$runtimeState || $r->{knownScan};
    $defs{$name}{helper}{mswKnownRuntime}=$runtimeState if exists($defs{$name}) && $ok && !$r->{abort} && !$r->{captureFailed};
    MSwitch_Diag_Known($name,$state) unless ($state//'') eq 'ok' && (!$ok || $r->{abort} || $r->{captureFailed});
    $MSwitch_Diag_OnceLast={scanOnly=>$r->{scanOnly},jumpOnce=>$r->{jumpOnce},device=>$name,status=>$r->{abort}?'aborted':'done',runId=>$r->{id},duration=>$r->{duration},elapsed=>$elapsed,
        runtimeState=>$runtimeState,runtimeEntries=>$r->{runtimeEntries},report=>$report,findings=>$r->{findings}||[]};
    if($r->{support} && !$r->{abort} && !$r->{captureFailed} && $r->{observeStarted} && $r->{supportTriggerCount} && ($r->{supportFinishedEarly} || (!$r->{manual} && $observed >= $r->{duration}))){
        $MSwitch_Diag_OnceLast->{omitted}=$r->{omitted}//0;
        $MSwitch_Diag_OnceLast->{fileErrors}=$r->{fileErrors}//0;
        $MSwitch_Diag_OnceLast->{supportOK}=1;
        $MSwitch_Diag_OnceLast->{supportFinishedEarly}=$r->{supportFinishedEarly}?1:0;
        $MSwitch_Diag_OnceLast->{observeElapsed}=sprintf('%.2f',$observed);
        $MSwitch_Diag_OnceLast->{supportSig}=$diagHash->($r->{signature});
    }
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
        grep { /\A(?:MSwitch_|disable\z|disabledForIntervals\z|readingList\z|setList\z)/ }
        keys %{$attr{$n}//{}};
    # Length-framing prevents delimiter collisions; only configuration, not reading values/events.
    my $sig=join '',map { my $v=$_->[1]//''; length($_->[0]).':'.$_->[0].length($v).':'.$v }
        (map { ["R:$_",$r{$_}] } sort keys %r),(map { ["A:$_",$a{$_}] } sort keys %a);
    return (\%r,\%a,$sig);
};

# Nur Metadaten lesen. Keine Set-/Get-Abfragen, keine Aenderung von Devices.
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
    my $directory=$mswBatchStepCache ? ($mswBatchStepCache->{names}//=[keys %defs]) : [keys %defs];
    for my $id (@$directory) {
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

my %ruleByInput=map {$baseNames{$_}=>$_} sort keys %baseNames;
$api->{ConfigScan}=sub {
    # Vorher: MSwitch_Diag_ConfigScan
    my ($h,$r,$a,$tips,$meta)=@_;
    my (%missing,%needs,%cmds,%context,%settings,@notes);
    my ($literalChecked,$literalTestId,$literalTest,$extraDb);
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
        my $nr='';
        if($code=~/^MSW_INPUT_(\d+)$/){
            my $key=$1;
            my $k=$ruleByInput{$key};
            $nr=$ruleNo{$k} if defined $k;
        }elsif($code eq 'VERGLEICH_FORMAT' && defined $value){
            my $lit=$literalEqual->($value);
            $nr=$lit?$ruleNo{$lit->[2]}:($value=~/["']/?'R027':'R014');
        }elsif($code eq 'VERGLEICH_TYP' && defined $value){
            my $mix=$mixedLiteral->($value);
            $nr=$ruleNo{$mix->{kind}} if $mix && $mix->{kind};
        }elsif($code eq 'REPEAT_ANZAHL'){$nr='R045'}
        elsif(defined $value && $code=~/^(AT_FORMAT|DELAY_FORMAT|REPEAT_ABSTAND_FORMAT)$/){
            my $pair=$baseFix->($code eq 'AT_FORMAT'?'clock':$code eq 'DELAY_FORMAT'?'duration':'repeat',$value);
            $nr=$ruleNo{$pair->[0]} if $pair;
        }
        $nr||=$numberFor->('',{},$code);
        $msg="$nr · $msg" if $nr;
        my $line="$sev | $code | $where | $msg";
        $line .= " | Ausdruck: ".MSwitch_Condition_LogValue($value) if defined $value;
        return if $seen{$line}++;
        $meta->{review}=1 if $meta && $code=~/^(GRUPPE_UNGENUTZT)$/;
        $count{$sev}++;
        return if !$mswCheckAll && @findings>=200;
        push @findings,$line;
        # Der Aktivstatus hat eine eigene, umschaltbare Anzeige im Gesamttest.
        if ($meta && $sev eq 'HINWEIS' && $code ne 'DEAKTIVIERT') {
            push @notes,"$where | $msg";
        }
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
            my $entry="$where | $code | $nr $tip";
            $entry =~ s/([\x00-\x1f\x7f])/sprintf("\\x%02X",ord($1))/ge;
            push @$tips,$entry;
        }
    };
    if (defined $name && exists $defs{$name} && $defs{$name}==$h) {
        my %safe=MSwitch_Safemode_Status($h);
        if ($safe{safeStage}) {
            my $issue=MSwitch_Diag_SafeIssue($h,$safe{safeStage});
            $add->('FEHLER',@$issue{qw(code where cause)},undef,$issue->{tip});
        }
        if(my $cfg=MSwitch_ImportInfo($h,0)){
            my %message=(
                CONFIG_DATEI_FEHLT=>'Externe Konfigurationsdatei fehlt oder ist nicht erreichbar.',
                CONFIG_DATEI_SCHREIBSCHUTZ=>'FHEM kann die externe Konfigurationsdatei nicht schreiben.',
                CONFIG_IMPORT_TEMPORAER=>'Externe Datei ohne nachweisbare dauerhafte Einbindung.',
                CONFIG_NEUSTART_RISIKO=>'Laden beim Neustart nicht gesichert. Einbindung kontrollieren.');
            for my $code(@{$cfg->{codes}}){
                $add->('WARNUNG',$code,'CFGFN',$message{$code},$cfg->{file},
                    $cfg->{policy} eq 'confirm'?'Bei einmaligem Import in die Hauptkonfiguration uebernehmen und FHEM speichern.':'Include und Dateizugriff pruefen. Keine automatische Verschiebung.');
            }
        }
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
            my $simple=$unquote->($text);$simple=~s/#\[se\]/;/g;
            if(length($simple)<512){
                if($simple=~/\A\s*\{\s*(?:my|our|state)\s+[a-zA-Z_]\w*\s*=\s*(?:$fixedNumber|$fixedString)\s*;?\s*\}\s*\z/){
                    $add->('FEHLER','PERL_VARIABLENZEICHEN',$where,MSwitch_Config_String('c1254'),undef,MSwitch_Config_String('c1255'));
                }elsif($simple=~/\A\s*\{\s*my\s+\$([a-zA-Z_]\w*)\s*=\s*(?:$fixedNumber|$fixedString)\s*;\s*(?:return\s+)?\$([a-zA-Z_]\w*)\s*;?\s*\}\s*\z/ && $1 ne $2){
                    $add->('WARNUNG','PERL_VARIABLENNAME',$where,MSwitch_Config_String('c1256'),undef,MSwitch_Config_String('c1255'));
                }
            }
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
            if(my $ex=$extraCondition->($text,$h)){
                $extraDb||=$storeNow->();
                unless(($extraDb->{memory}{$ex->{rule}}||{})->{disabled}){
                    $add->($ex->{sev},$ex->{code},$where,MSwitch_Config_String($ex->{help}),$text,MSwitch_Config_String('c1253'));
                }
            }
            for my $note (@{$logic->($text)}){$add->($note->[0],$note->[1],$where,$note->[2],$note->[3],MSwitch_Config_String($note->[1]=~/^MSW_INPUT_/ ? 'c1253':$note->[1] eq 'VERGLEICH_TYP'?'c1197':$note->[1] eq 'VERGLEICH_FORMAT'?'c1190':'c991'))}
            my $testToken=$parse->('testliteral',$text);
            if($testToken && $testToken->[0] eq '1 == 1'){
                if(!$literalChecked++) {($literalTestId,$literalTest)=$literalEntry->($storeNow->())}
                if($literalTestId && defined($rewrite->('testliteral',$testToken,$literalTest->{steps}))){
                    $add->('WARNUNG','TESTREGEL_BEDINGUNG',$where,'TESTREGEL_BEDINGUNG_1: optionale Umformung des Testmusters',$text,'Nur nach eigener Bestaetigung in "eins" eq "eins" umformen.');
                }
            }
            my $token=$parse->('condition',$text);
            if($token && $token->[4] eq '='){
                $add->('WARNUNG','VERGLEICH_FORMAT',$where,MSwitch_Config_String('c758')||'Vergleich prüfen',$text,MSwitch_Config_String('c759')||'eq oder == prüfen');
            }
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
                my $case=$sameCase->($rd,keys %{$defs{$d}{READINGS}||{}});
                push @notes,"$d:$rd fehlt in $where. ".($case?"Schreibweise prüfen: $case":'Reading und Initialisierung pruefen.');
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
    my $trigger=$r->{'.Trigger_device'}//'';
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
        if(defined $timerFix->($r->{".Trigger_time_$i"}//'')){
            $add->('WARNUNG','TIMER_IDENTISCH',".Trigger_time_$i",'Identische feste Timer im gleichen Feld',$time,'Doppelte Einträge nach Prüfung zusammenfassen. Die Zeitplanung wird neu berechnet.');
        }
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
                $add->('FEHLER','TIMER_OHNE_ZEIT',$loc,'Keine aktive TIME-, RANDOM- oder REPEAT-Angabe',$spec,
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
                        $add->('FEHLER','TIMER_REPEAT_FENSTER',$loc,'Wiederholungsfenster leer oder umgekehrt; nativer Parser plant keine Wiederholung',$v,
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
    $add->('WARNUNG','FELDANZAHL','.Device_Affected_Details_new',$h->{helper}{mswStructureRowsError}) if $h->{helper}{mswStructureRowsError};
    if ($details eq '' && ($r->{'.Device_Affected_Details'}//'') !~ /\A(?:|no_device)\z/) {
        $add->('WARNUNG','ALTE_ZWEIGDATEN','.Device_Affected_Details','Nur Altformat vorhanden; keine automatische Migration durch Diagnose');
    }
    # R102: Nur statisch erkennbare interne Einstiege. Keine Bedingungen auswerten.
    my %entry;
    my $expert=($a->{MSwitch_Expert}//0) eq '1';
    my $mode102=$a->{MSwitch_Mode}//'Notify';
    my $mark=sub {
        my ($side,$id)=@_;
        $entry{$side}{$expert?$id:'*'}=1;
    };
    if (!MSwitch_Trigger_IsEmpty($trigger) || ($a->{MSwitch_Selftrigger_always}//0)>0) {
        for my $i (0,1) {
            my $dir=$i?'off':'on';
            if ($mode102 eq 'Toggle') {
                $mark->($i,0) unless MSwitch_Trigger_IsEmpty($r->{'.Trigger_on'});
            } elsif (!MSwitch_Trigger_IsEmpty($r->{".Trigger_cmd_$dir"}) ||
                     ($mode102 eq 'Full' && !MSwitch_Trigger_IsEmpty($r->{".Trigger_$dir"}))) {
                $mark->($i,0);
            }
        }
        for my $line (split /\r?\n/,$r->{'.Distributor'}//'') {
            $mark->($1-1,$2) if $line =~ /=>cmd([12]) +ID +(\d+)(?: |$)/;
        }
    }
    for my $k (1..5) {
        for my $t (split /\[NEXTTIMER\]/,$r->{".Trigger_time_$k"}//'') {
            next if MSwitch_Trigger_IsEmpty($t) || $t eq 'NoTimer';
            my $id=0;
            if ($k>=3) {
                if ($t =~ /(?:^|\|)ID=(\d+)(?:\||$)/) {$id=$1}
                elsif ($t =~ /[{}\[\]\$]/) {$id='*'}
            }
            $mark->(0,$id) if $k%2;
            $mark->(1,$id) if $k==5 || !($k%2);
        }
    }
    # Selbstaufrufe und explizite set-Befehle in freien Aktionen.
    for my $row (split /#\[ND\]/,$details) {
        my ($dev,@v)=split /#\[NF\]/,$row,-1;
        next unless @v==22;
        $dev=~s/-AbsCmd\d+$//;
        for my $i (0,1) {
            next if $v[$i] eq 'no_action' || !length $v[$i];
            my $text=$v[$i+2];
            $text="set $name $v[$i] $text" if $dev eq $name || $dev eq 'MSwitch_Self' || $dev eq '$SELF';
            $text=~s/#\[sp\]/ /g;
            while ($text =~ /\bset\s+(?:\Q$name\E|\$SELF|MSwitch_Self)\s+(exec_cmd_[12]|on|off|toggle)\b(?:\s+ID\s+([\d,]+))?/g) {
                my ($cmd,$list)=($1,$2//'0');
                for my $id (split /,/,$list) {
                    $mark->(0,$id) if $cmd=~/^(?:on|exec_cmd_1|toggle)$/;
                    $mark->(1,$id) if $cmd=~/^(?:off|exec_cmd_2|toggle)$/;
                }
            }
        }
    }
    # MSwitch_Set_OnOff ruft MSwitch_Exec_Notif mit ID 0 auf.
    if ($mode102 eq 'Full' || $mode102 eq 'Toggle') {
        $mark->(0,0); # on -> CMD1
        $mark->(1,0); # off -> CMD2
    }
    my %ids;
    my $nrows=0;
    for my $row (split /#\[ND\]/,$details) {
        next if $row eq '';
        my @f=split /#\[NF\]/,$row,-1;
        my $branch=$f[0]//'(leer)';
        ++$nrows;
        my $where="Zweig $branch (ID ".($f[14]//'fehlt').")";
        if (@f!=23) {
            my $safe=@f>=19 && @f<23;
            $add->($safe?'WARNUNG':'FEHLER','FELDANZAHL',$where,"V6.3 erwartet genau 23 Felder, gefunden ".scalar(@f),undef,
                $safe?'Bekannte fehlende Endfelder; bei Initialisierung/Reload nach lokaler Sicherung ergänzen.':'Nicht eindeutig ergänzbar. Gültige V6.3-Konfiguration prüfen.');
        }
        $add->('FEHLER','ZWEIG_DOPPELT',$where,'Befehlszweig mehrfach in Detaildaten') if $rows{$branch}++;
        # Wie im Aktionspfad sind gelistete direkte Device-Namen ohne Suffix erlaubt.
        my $target;
        if ($branch =~ /\A(.+)-AbsCmd\d+\z/) { $target=$1; }
        elsif (exists $listed{$branch} && exists $defs{$branch} && $branch =~ $literal && $branch !~ /-AbsCmd/) {
            $target=$branch;
        } else {
            $add->('FEHLER','ZWEIG_KENNUNG',$where,'Ungueltige Befehlszweigkennung'); next;
        }
        $add->('WARNUNG','ZWEIG_ID_FEHLT',$where,'Keine ID eingetragen. Zuordnung vor einer Vergabe prüfen.') if !defined($f[14]) || $f[14] eq '';
        if (defined($f[14]) && $f[14] ne '') {
            if ($f[14] =~ /\A[0-9]+\z/) {
                $ids{$f[14]}=1 if $listed{$branch} && @f>=19 && @f<=23;
            }
            else {
                $add->('FEHLER','ZWEIG_ID_FORMAT',$where,'Zweig-ID ist keine nichtnegative ganze Zahl',$f[14],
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
            if (@f==23 && $listed{$branch} && $mode102 ne 'Dummy' && $name ne 'MSwitch_Config'
                && ($f[14]//'') =~ /^\d+$/ && $cmd !~ /^(?:undefined|undef|no_device|\s*)$/
                && !(($target eq 'FreeCmd' || $cmd eq '[FREECMD]') && $arg !~ /\S/)
                && !$entry{$i}{'*'} && !$entry{$i}{$f[14]}) {
                $extraDb||=$storeNow->();
                $add->('HINWEIS','MSW_INPUT_1542',$ctx,MSwitch_Config_String('c1543'))
                    unless ($extraDb->{memory}{cmd_unreached}||{})->{disabled};
            }
            if(exists $defs{$target} && ($defs{$target}{TYPE}//'') eq 'dummy' && length(AttrVal($target,'setList','')) && $cmd=~/\A[\w.-]+\z/){
                my %set=map {my ($k,$v)=split /:/,$_,2;($k=>$v//'')} split /\s+/,AttrVal($target,'setList','');
                if(!exists $set{$cmd} && !exists $set{'state'} && !exists $set{'*'}){
                    my $match=$sameCase->($cmd,keys %set);
                    $add->('WARNUNG',$match?'COMMAND_CASE':'COMMAND_UNKNOWN',$ctx,"Befehl $cmd fehlt in der setList von $target",$cmd,$match?"Schreibweise prüfen: $match":'Befehle prüfen: '.substr(join(', ',sort keys %set),0,160)) if %set && grep {length} values %set;
                }elsif(defined $set{$cmd} && $set{$cmd}=~/\A[\w.-]+(?:,[\w.-]+)+\z/ && $arg=~/\A[\w.-]+\z/){
                    my @values=split /,/,$set{$cmd};
                    my $match=$sameCase->($arg,@values);
                    $add->('WARNUNG',$match?'ARGUMENT_CASE':'ARGUMENT_UNKNOWN',$ctx,'Wert fehlt in der Auswahlliste',$arg,'Zulässige Werte: '.$set{$cmd}) unless grep {$_ eq $arg} @values;
                }
            }

            my $free=$target eq 'FreeCmd' || $cmd eq '[FREECMD]';
            $add->('WARNUNG','FREECMD_LEER',$ctx,'FreeCmd ohne Anweisung') if $free && $arg eq ''
                && !($target eq 'FreeCmd' && $cmd eq 'cmd' && ($f[2-$i]//'') eq 'cmd' && ($f[4-$i]//'') =~ /\S/);
            $expr->($arg,"$ctx Argument",0,$free && $arg =~ /[{}]/);
            $expr->($cmd,"$ctx Befehl",0,0);
            if ($free && $arg =~ /\A\s*(?:set|get)\s+([A-Za-z_][A-Za-z0-9_.-]*)\s+[^;\r\n]+\z/) {
                $device->($1,"$ctx FreeCmd",'WARNUNG');
            }
            $add->('WARNUNG','DELAY_MODUS',$ctx,"Unbekannter Zeitmodus $mode",$mode) if $mode ne '' && $mode !~ /\A(?:delay[012]|at0[12]?|at1|at2)\z/;
            if ($mode =~ /\Adelay[012]\z/) {
                if ($delay eq '' || $delay eq '[random]') {
                    # Leerer Wert bedeutet sofort; Random wird erst nativ bestimmt.
                } elsif ($delay =~ /[\[\{\$]/) {
                    $expr->($delay,"$ctx Delay",0,0);
                } elsif ($delay =~ /\A-\d+(?:\.\d+)?\z/) {
                    $add->('FEHLER','DELAY_NEGATIV',$ctx,'Negativer Delay: nativer Aufruf ueberspringt den Zweig',$delay,
                        'Nichtnegative Verzoegerungsdauer bewusst eintragen.');
                } elsif (!defined MSwitch_Delay_Duration($delay)) {
                    my @opt=$ruleOptions->($delay,$mode);
                    $add->('FEHLER','DELAY_FORMAT',$ctx,'Nativer Delayparser akzeptiert nichtnegative Sekunden (auch Dezimalwerte) oder genau HH:MM:SS; Zweig wird uebersprungen',$delay,
                        @opt?'Vermutung: '.$opt[0][1].' – Dauer vor Übernahme prüfen.':'Verzoegerung als Sekunden mit Dezimalpunkt (z. B. 0.2) oder zweistelliges HH:MM:SS eingeben.');
                } elsif ($delay =~ /\A(\d\d):(\d\d):(\d\d)\z/ && ($2>59 || $3>59)) {
                    my $seconds=MSwitch_Delay_Duration($delay);
                    my $fixed=$seconds<360000?sprintf('%02d:%02d:%02d',int($seconds/3600),int($seconds/60)%60,$seconds%60):"$seconds";
                    $add->('WARNUNG','DELAY_ZEIT',$ctx,"Zeitformat nicht normgerecht; nativer Delay wird mit $seconds Sekunden eingeplant",$delay,
                        "In $fixed normalisieren; die Dauer bleibt unveraendert.");
                }
            } elsif ($mode =~ /\Aat/) {
                if ($delay ne '' && $delay ne '0' && $delay !~ /[\[\{\$]/ && $delay !~ /\A(?:[01][0-9]|2[0-3]):[0-5][0-9]:[0-5][0-9]\z/) {
                    $add->('FEHLER','AT_FORMAT',$ctx,'Feste Ausfuehrungszeit erfordert HH:MM:SS',$delay,
                        'Gueltige feste Uhrzeit zweistellig in HH:MM:SS eintragen; nicht mit einer Sekunden-Dauer verwechseln.');
                }
                if ($delay =~ /\A(\d+):(\d\d):(\d\d)\z/) {
                    my ($hh,$mm,$ss)=($1,$2,$3);
                    $add->('FEHLER','DELAY_ZEIT',$ctx,"Zeit $delay: Minuten/Sekunden ausserhalb 0..59",$delay) if $mm>59 || $ss>59;
                    $add->('WARNUNG','AT_ZEIT',$ctx,"Uhrzeit $delay: Stunden ausserhalb 0..23",$delay) if $hh>23;
                } elsif ($delay ne '' && $delay !~ /\A\d+(?:\.\d+)?\z/) {
                    if ($delay =~ /[\[\{\$]/) { $expr->($delay,"$ctx Delay",0,0); }
                    else { $add->('WARNUNG','DELAY_ZEIT',$ctx,"Zeitangabe nicht als Zahl oder HH:MM:SS erkennbar: ".MSwitch_Condition_LogValue($delay)); }
                }
            } elsif ($delay ne '' && $delay !~ /\A\d+(?:\.\d+)?\z/ && $delay !~ /\A\d\d:\d\d:\d\d\z/) {
                if ($delay =~ /[\[\{\$]/) { $expr->($delay,"$ctx Delay",0,0); }
                else { $add->('WARNUNG','DELAY_ZEIT',$ctx,"Zeitangabe nicht als Zahl oder HH:MM:SS erkennbar: ".MSwitch_Condition_LogValue($delay)); }
            }
        }
        my ($repeats,$interval)=map { $_//'' } @f[11,12];
        $repeats='0' if $repeats eq 'undefined';
        $add->('FEHLER','REPEAT_ANZAHL',$where,'Wiederholungsanzahl ist keine nichtnegative Ganzzahl',$repeats) if $repeats ne '' && $repeats !~ /\A\d+\z/ && $repeats !~ /\A\s*\+?\d+(?:\.0+)?\s*\z/ && $repeats !~ /[\[\{\$]/;
        if ($repeats =~ /\A\d+\z/ && $repeats>0 && $interval =~ /\A(?:|0+(?:\.0+)?)\z/) {
            $add->('WARNUNG','REPEAT_ABSTAND',$where,'Wiederholungen mit leerem/Null-Abstand; Zeitplanung kontrollieren',$interval);
        }
        if ($repeats =~ /\A\d+\z/ && $repeats>0 && $interval ne '' && $interval ne 'undefined' && $interval !~ /[\[\{\$]/ && $interval !~ /\A\d+(?:\.\d+)?\z/) {
            # Numerisch gueltige Sonderformen bleiben ein Formathinweis.
            my $numeric=$interval =~ /\A\s*\+?(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)(?:[eE][+-]?[0-9]+)?\s*\z/;
            my $comma=$interval =~ /\A([0-9]+),([0-9]+)\z/ ? $1 : undef;
            my $msg=defined($comma) ? "Dezimalkomma im Wiederholungsabstand. Geplant werden $comma s pro Wiederholung." :
                $numeric ? 'Unübliche Schreibweise des Wiederholungsabstands' : 'Ungültiger Wiederholungsabstand. Die Zeitplanung ist fehlerhaft.';
            $add->($numeric?'HINWEIS':'FEHLER','REPEAT_ABSTAND_FORMAT',$where,$msg,$interval,
                'Abstand in Sekunden mit Dezimalpunkt angeben, zum Beispiel 0.5 für eine halbe Sekunde.');
        }
        $expr->($interval,"$where Wiederholungsabstand",0,0) if $interval =~ /[\[\{\$]/;
        $add->('WARNUNG','ZWEIG_NICHT_GELISTET',$where,'Detailzweig fehlt in .Device_Affected') unless exists $listed{$branch};
    }
    for my $branch (sort keys %listed) {
        $add->('WARNUNG','ZWEIGDETAIL_FEHLT','.Device_Affected',"Keine Detailzeile fuer $branch") unless exists $rows{$branch};
    }
    # Nur referenzierbare IDs zählen. Verwaiste Detailzeilen sind kein gültiges Ziel.
    my @extra=sort grep {$_>scalar(keys %listed)} keys %ids;
    if (@extra) {
        $add->('HINWEIS','ID_BESTAND','Zweig-IDs',
            'ID oberhalb der Zweiganzahl bleibt erhalten: '.join(', ',@extra).'. Keine Neunummerierung erforderlich.');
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
            $msg.=' Direktes Befehlsziel: Kompatible Geräte prüfen oder nur den betroffenen Zweig löschen.' if grep {/^Zweig \Q$dev\E(?:-AbsCmd\d+)? \(ID [^)]+\)\z/} keys %{$missing{$dev}};
            $msg.=' In der Bedingung den Geraetenamen vor dem Doppelpunkt und das Reading pruefen. Das Befehlsziel bleibt erhalten.' if grep {/ Bedingung\z/} keys %{$missing{$dev}};
            $msg.=' Gruppe: Fehlendes Mitglied einzeln ersetzen oder entfernen. Vor dem Entfernen die Zuordnung pruefen. Leere Gruppen sind gesperrt.' if grep {/^Gruppe /} keys %{$missing{$dev}};
            push @notes,$msg;
            if (ref($tips) eq 'ARRAY') {
                $msg.=' Weitere MSwitch-Verweise: '.join(', ',@{$others{$dev}}).'.' if $others{$dev};
                push @$tips,"$dev | DEVICE_FEHLT | $msg";
            }
        }
    }
    my ($reg,$detail)=$registration->($h);
    if ($reg) {
        push @notes,"FHEM-Trigger: $reg – $detail";
        $add->($reg,'TRIGGER_REGISTRIERUNG','FHEM-Trigger',$detail) if $reg eq 'FEHLER' || $reg eq 'WARNUNG';
    }
    if ($meta) {
        $meta->{missing}=[sort keys %missing] if %missing;
        $meta->{notes}=\@notes if @notes;
    }
    my $summary=sprintf('Zweige %d | FEHLER %d | WARNUNG %d | HINWEIS %d',$nrows,map {$count{$_}//0} qw(FEHLER WARNUNG HINWEIS));
    $summary.=" | FHEM-Trigger: $reg – $detail" if $reg;
    push @findings,'HINWEIS | AUSGABE_BEGRENZT | Weitere Befunde nur in Anzahl enthalten' if scalar(@findings)<($count{FEHLER}//0)+($count{WARNUNG}//0)+($count{HINWEIS}//0);
    return ($summary,\@findings);
};

# Aktuelle Markierungen vom unveraenderten historischen Bericht trennen.
$api->{RecheckSaved}=sub {
    my ($h)=@_;
    my $n=$h->{NAME};
    my ($r,$a)=MSwitch_Diag_ConfigSnapshot($h);
    return unless ref($r) eq 'HASH' && ref($a) eq 'HASH';
    my ($sum,$lines)=MSwitch_Diag_ConfigScan($h,$r,$a);
    return unless ref($lines) eq 'ARRAY' && $sum =~ /FEHLER (\d+) \| WARNUNG (\d+)/;
    my ($errors,$warnings)=($1,$2);
    my $last=$MSwitch_Diag_OnceLast;
    my $same=$last && $last->{device} eq $n;
    my $batch=$main::MSwitch_Diag_BatchLast||{};
    my $runtime=$h->{helper}{mswKnownRuntime}//($same ? ($last->{runtimeState}//'') :
        $batch->{firstRuntimeError}{$n}?'error':$batch->{runtimeWarnings}{$n}?'warning':'');
    if($same){
        $last->{findings}=[map {
            my ($severity,$code,$where,$message)=split / \| /,$_,4;
            +{severity=>$severity,code=>$code,where=>$where,message=>substr($message//'',0,320)}
        } grep {/^(?:FEHLER|WARNUNG) \| /} @$lines];
        ++$last->{findingRevision};
        my $step=$MSwitch_Diag_Repair ? ($MSwitch_Diag_Repair->{step}//0)+1 : 0;
        delete $last->{repair};
        $MSwitch_Diag_Repair=undef;
        if(($errors || $warnings) && $last->{status} eq 'done'){
            my $plan=eval {MSwitch_Diag_RepairPlan($h,MSwitch_Diag_ConfigSnapshot($h))};
            if($plan){
                $plan->{step}=$step||$last->{findingRevision};
                $plan->{preview}{token}=$last->{runId}.'.fix'.$plan->{step};
                $MSwitch_Diag_Repair=$plan;
                $last->{repair}=$plan->{preview};
            }
        }
    }
    MSwitch_Diag_Known($n,$errors || $runtime eq 'error'?'error':$warnings || $runtime eq 'warning'?'warning':'ok');
    return 1;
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
        if ($ok && $run->{phase} eq 'setup') {
            my @list;
            for my $line (@$lines) {
                my ($severity,$code,$where,$message)=split / \| /,$line,4;
                next unless defined $message && $severity =~ /\A(?:FEHLER|WARNUNG)\z/;
                push @list,{severity=>$severity,code=>$code,where=>$where,message=>substr($message,0,320)};
            }
            $run->{findings}=\@list;
            $run->{knownScan}=$summary =~ /FEHLER [1-9]/?'error':$summary =~ /WARNUNG [1-9]/?'warning':'ok';
        }
        $run->{candidate}=undef;
        if ($ok && $run->{phase} eq 'setup' && ($summary =~ /(?:FEHLER|WARNUNG) [1-9]/ || (grep {/ \| (?:GRUPPE_UNGENUTZT) \| /} @$lines) || $canStop->($resources->($h)))) {
            $run->{candidate}=eval { MSwitch_Diag_RepairPlan($h,MSwitch_Diag_ConfigSnapshot($h)) };
            if ($run->{candidate}) {
                $run->{footer}.="\nKorrekturvorschläge: ".$run->{candidate}{preview}{remaining}.". Jede Aenderung einzeln pruefen und bestaetigen.";
                $run->{footer}.=" Weitere Kandidaten werden nach dem naechsten Schritt geprueft (Arbeitslimit)." if $run->{candidate}{preview}{limited};
                if (($run->{candidate}{preview}{source}//'') eq 'learned') {
                    my $p=$run->{candidate}{preview};
                    $run->{footer}.=$p->{testLabel}?"\nTestregel (simulierte Belege): $p->{number} $p->{testLabel} | Vorschau und Bestaetigung erforderlich.":"\nErlernte Regel: $p->{number} $p->{rule} | $p->{evidence} verifizierte Beispiele. Vorschau und Bestaetigung erforderlich.";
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
        if ($MSwitch_Diag_OnceRun->{phase} eq 'observe' && gettimeofday()<$MSwitch_Diag_OnceRun->{until} &&
                $routine =~ /\A(?:MSwitch_Notify_Dispatch|MSwitch_Execute_Timer|MSwitch_Delay_Execute|MSwitch_Repeat_Execute|MSwitch_Set)\z/ &&
                (!$MSwitch_Diag_OnceRun->{batch} || exists $MSwitch_Diag_OnceRun->{batch}{$name})) {
            # Ein Bit pro beobachtetem Device, auch bei Millionen Events.
            $MSwitch_Diag_OnceRun->{learnObserved}{$name}=1 if !$MSwitch_Diag_OnceRun->{support} && $learningOn->();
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
            my $guard=MSwitch_Log_CallBegin($name,"LAUFZEITFEHLER $routine",1,$origin//($MSwitch_Diag_Cause||{})->{supportOrigin});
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
    my $run=$MSwitch_Diag_OnceRun;
    if($run && (!$run->{support} || MSwitch_Diag_SupportScope($name)) && $learningOn->() && ($run->{phase}//'') eq 'observe' && gettimeofday()<$run->{until}
        && ($run->{batch}?exists $run->{batch}{$name}:$run->{device} eq $name)
        && (!defined($ret)||$ret eq ''||$ret eq 'OK') && $command=~/\Aset $atom $atom(?: $atom)?\z/
        && keys(%{$run->{executed}{$name}||{}})<64){
        my $side=MSwitch_Runtime_Cmd($cmd);
        $run->{executed}{$name}{$aKey->($id//'', $side,$command)}=1 if $side;
    }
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

$api->{FileStatus}=sub {
    return {gate=>$devGate?1:0,learning=>$devBundle?1:0,async=>$dispatcher?1:0,
        jobs=>$dispatcher?$dispatcher->{busy}->():0};
};
$api->{IdleBusy}=sub {return $dispatcher && $dispatcher->{busy}->() ? 1:0};
$api->{ReleaseOptional}=sub {
    return 0 if $dispatcher && $dispatcher->{busy}->();
    $devControl=undef; $devEngine=undef; $perlEngine=undef; $devBundle=undef;
    $dispatcher=undef; $devGate=undef;
    return 1;
};

# Vorschau nur auf lokalen Kopien. Keine Timer, Logstufen oder Diagnoseberichte anfassen.
$api->{ReviewSave}=sub {
 my ($h,$cmd,$args,$reply)=@_;
 my $n=$h->{NAME}; my ($r,$a,$sig)=MSwitch_Diag_ConfigSnapshot($h);
 my %c=%$r; my $key='.Device_Affected_Details_new'; my $arg=$args->[0]//'';
 my $branch=$cmd=~/^detailsraw/; my $timer=$cmd eq 'set_trigger_ajax';
 my $dry=sub {our $MSwitch_PreviewOnly;local $MSwitch_PreviewOnly=1;my $x=MSwitch_Set_DetailsRaw($h,$n,$cmd,$_[0]);die 'row' unless ref $x;return MSwitch_Hex($x->{raw})};
 my @t;
 if($branch){$c{$key}=$dry->($arg)}
 elsif($timer){
  @t=MSwitch_UI_TriggerFields($arg);die 'wire' unless @t>=7;
  $c{'.Trigger_device'}=$t[0];$c{".Trigger_time_$_"}=$t[$_] eq 'NoTimer'?'':$t[$_] for 1..5;
  $c{'.Trigger_condition'}=$t[6] eq 'NoCondition'?'':MSwitch_Hex($t[6]);
  $c{'.Trigger_Whitelist'}=$t[7]//'';
 }elsif($cmd eq 'trigger'){
  my @x=@$args[0,1,3,4];s/~/ /g for @x;@c{qw(.Trigger_on .Trigger_off .Trigger_cmd_on .Trigger_cmd_off)}=@x;
 }elsif($cmd eq 'setbridge'){
  $arg=~s/\[NL\]/\n/g;$arg=~s/\[SP\]/ /g;$c{'.Distributor'}=$arg;
 }elsif($cmd eq 'devices'){
  my %rows=map {my ($b)=split /#\[NF\]/;($b=>$_)} split /#\[ND\]/,MSwitch_Asc($r->{$key});
  my @names;for my $dev(split /,/,$arg){push @names,"$dev-AbsCmd1",grep { /^\Q$dev\E-AbsCmd\d+$/ && $_ ne "$dev-AbsCmd1" } keys %rows}
  $c{'.Device_Affected'}=$arg eq 'null'?'no_device':join(',',sort @names);
  $c{$key}=MSwitch_Hex(join('#[ND]',map {$rows{$_}//MSwitch_Structure_BlankRow($_)} sort @names)) unless $arg eq 'null';
 }else{die 'scope'}
 my $scan=sub {my (undef,$l)=MSwitch_Diag_ConfigScan($h,$_[0],$a);die 'scan' unless ref $l eq 'ARRAY';return grep {/^(?:FEHLER|WARNUNG) \| / || /^HINWEIS \| MSW_INPUT_(?:1508|1515|1542) \| /} @$l};
 my %old=map {$_=>1} $scan->($r);
 my @lines=sort grep {!$old{$_}} $scan->(\%c);
 my $stale={stop=>'MSW_SAVE_ERROR: Stand geändert. Bitte erneut speichern.'};
 return length($reply)?$stale:{} unless @lines;
 my @out;my @plans;my %used;
 if(($branch||$timer) && grep {!/^HINWEIS /} @lines){
  my $db=$storeNow->();local $mswRepairStore=$db;
  my ($list)=$discover->($h,\%c,$a,$sig,$db);
  my $tries=0;
  for my $v(@$list){
   next unless ($timer && $v->{field} eq 'timer') || ($branch && defined $v->{col} && $v->{col}>=1 && $v->{col}<=12);
   next unless grep {index($_," | $v->{code} | ")>=0 && index($_,$v->{branch})>=0} @lines;
   last if ++$tries>10;
   my $p=$selectPlan->($h,\%c,$a,$sig,$v->{pick});next unless $p && $p->{kind}=~/^(branch|timer)$/;
   my $loc=join(':',$v->{branch},$v->{col}//0);next if $used{$loc}++;
   my $value=$p->{hex};
   if($branch){
    my @rows=split /#\[ND\]/,MSwitch_Asc($value);my @f=split /#\[NF\]/,$rows[$v->{row}],-1;
    $value=$f[$v->{col}];next if !defined($value)||$value=~/#\[(?:DN|NF|ND)\]/;
   }
   my %test=%c;$test{$timer?$v->{branch}:$key}=$p->{hex};
   my %left=map {$_=>1} $scan->(\%test);
   next unless grep {!$left{$_} && index($_," | $v->{code} | ")>=0} @lines;
   push @plans,[$v,$value];
  }
 }
 @plans=sort {$main::a->[0]{pick} cmp $main::b->[0]{pick}} @plans;
 @out=map {my ($v,$value)=@$_;+{branch=>$v->{branch},col=>$v->{col}//0,before=>$v->{before},after=>$value,number=>$v->{number},code=>$v->{code}}} @plans;
 my $token=$diagHash->(join("\0",$n,$sig,$cmd,@$args,@lines,map {join("\0",$_->[0]{pick},$_->[1])} @plans));
 unless(length $reply){
  return {stop=>'MSW_REVIEW '.MSwitch_UI_JSON({lines=>\@lines,fixes=>\@out,token=>$token,labels=>[map {MSwitch_Config_String("c$_")} 1169..1176]})};
 }
 my ($proof,$pick)=split /:/,$reply,2;
 return $stale unless $proof eq $token && defined $pick && $pick=~/\A(?:\d+(?:,\d+)*)?\z/;
 my %chosen=map {$_=>1} split /,/,$pick;
 return $stale if grep {$_>=@plans} keys %chosen;
 if(keys %chosen){
  my @pairs=$branch?split(/#\[DN\]/,urlDecode($arg),-1):();
  for my $j(keys %chosen){
   my ($v,$value)=@{$plans[$j]};
   if($timer){return $stale unless $v->{branch}=~/^\.Trigger_time_([1-5])$/;$t[$1]=$value;next}
   my $col=$v->{col};$col=$col==7?8:$col==8?7:$col;
   my $found=0;
   for(my $i=0;$i+1<@pairs;$i+=2){
    next unless $pairs[$i] eq $v->{branch};
    my @f=split /#\[NF\]/,$pairs[$i+1],-1;return $stale unless $f[$col-1] eq $v->{before};
    $f[$col-1]=$value;$pairs[$i+1]=join('#[NF]',@f);$found++;
   }
   return $stale unless $found==1;
  }
  if($branch){
   my $wire=join('#[DN]',@pairs);$wire=~s/(.)/sprintf('%%%02X',ord($1))/ges;
   $args->[0]=$wire;$c{$key}=$dry->($wire);
  }else{
   $t[7]//='';$args->[0]='v2.'.join('.',map {unpack('H*',$_)} @t);
   $c{".Trigger_time_$_"}=$t[$_] eq 'NoTimer'?'':$t[$_] for 1..5;
  }
  my %allowed=map {$_=>1} @lines;
  my @remain=grep {!$old{$_}} $scan->(\%c);
  return $stale if grep {!$allowed{$_}} @remain;
 }
 return {finish=>sub {for my $i(0..$#plans){$feedback->($plans[$i][0],$n,$chosen{$i}?'accepted':'rejected',undef)}}};
};
return $api;
