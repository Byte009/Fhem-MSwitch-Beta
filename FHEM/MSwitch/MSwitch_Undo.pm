# MSwitch: persistent, bounded Undo/Redo journal. Loaded only on demand.
package main;
use strict;
use warnings;
use JSON::PP ();
use Digest::SHA ();
use MIME::Base64 ();
use Encode ();
use File::Spec ();
use File::Path ();
use File::Temp ();
use Fcntl qw(O_RDONLY O_NOFOLLOW);
use IO::Handle ();
our (%defs,%attr);
my $json=JSON::PP->new->ascii->canonical->max_depth(32);
my $sha=sub { Digest::SHA::sha256_hex($json->encode($_[0])) };
my $pack=sub {
    my $v=defined $_[0]?"$_[0]":'';
    return (utf8::is_utf8($v)?'u'.MIME::Base64::encode_base64(Encode::encode_utf8($v),''):'b'.MIME::Base64::encode_base64($v,''));
};
my $unpack=sub {
    my $v=shift;
    die "Wertformat" unless defined($v) && !ref($v) && $v=~/\A[ub][A-Za-z0-9+\/=]*\z/ && length($v)<=2796204;
    my $raw=MIME::Base64::decode_base64(substr($v,1));
    return substr($v,0,1) eq 'u'?Encode::decode('UTF-8',$raw,Encode::FB_CROAK()):$raw;
};
my %rkey=map {$_=>1} qw(.V_Check .First_init .Trigger_device .Trigger_Whitelist .Trigger_on .Trigger_off .Trigger_cmd_on .Trigger_cmd_off .Trigger_condition .Trigger_time_1 .Trigger_time_2 .Trigger_time_3 .Trigger_time_4 .Trigger_time_5 .Trigger_log .Device_Affected .Device_Affected_Details_new .Device_Affected_Details .Distributor .sortby .sysconf);
my $attrkey=sub {
    my $k=shift;
    return defined($k) && $k=~/\A(?:MSwitch_[A-Za-z0-9_]+|disable|disabledForIntervals|readingList|setList)\z/
       && $k!~/\AMSwitch_(?:Debug|LogLevel|LogMaxMB|LogFile|Statistic|INIT|Reset_EVT_CMD[12]_COUNT|Read_Log|DeleteCMDs|Undo.*)\z/
       && !MSwitch_UI_RetiredAttr($k);
};
my $canonicalRows=sub {
    my ($v)=@_;
    my $vk='R:.V_Check';my $rk='R:.Device_Affected_Details_new';
    return $v unless exists($v->{$vk}) && $unpack->($v->{$vk}) eq 'V6.3' && exists($v->{$rk});
    my ($new,$count,$error)=MSwitch_Structure_StoredRows($unpack->($v->{$rk}),1);
    die "Undo: $error" if $error;
    $v->{$rk}=$pack->($new) if $count;
    return $v;
};
my $snap=sub {
    my ($h,$events)=@_;
    my $n=$h->{NAME}; my %v;
    for my $k (keys %rkey) {
        $v{"R:$k"}=$pack->($h->{READINGS}{$k}{VAL}) if exists $h->{READINGS}{$k} && defined $h->{READINGS}{$k}{VAL};
    }
    for my $k (keys %{$attr{$n}//{}}) {
        $v{"A:$k"}=$pack->($attr{$n}{$k}) if $attrkey->($k);
    }
    $v{'E:.Device_Events'}=$pack->($h->{READINGS}{'.Device_Events'}{VAL}) if $events && exists($h->{READINGS}{'.Device_Events'}) && defined($h->{READINGS}{'.Device_Events'}{VAL});
    return $canonicalRows->(\%v);
};
my $core=sub {my %v=%{$_[0]};delete $v{'E:.Device_Events'};return \%v};
my $eq=sub {$sha->($_[0]) eq $sha->($_[1])};
my $coreeq=sub {$eq->($core->($_[0]),$core->($_[1]))};
my $pendingeq=sub {my ($p,$cur)=@_;return $coreeq->($p->{before},$cur) && (!$p->{events} || ($p->{before}{'E:.Device_Events'}//'!') eq ($cur->{'E:.Device_Events'}//'!'))};
my $root=sub {File::Spec->rel2abs(File::Spec->catdir(AttrVal('global','backupdir','restoreDir'),'MSwitch','Undo'))};
my $id=sub {my $uuid=shift;die 'Keine eindeutige Gerätekennung' unless defined($uuid)&&length($uuid)&&length($uuid)<256;return Digest::SHA::sha256_hex($uuid)};
my $path=sub {my ($dir,$uuid)=@_;return File::Spec->catfile($dir,$id->($uuid).'.json')};
my $dircheck=sub {
    my ($dir,$create)=@_;
    if(!-e $dir && !-l $dir){return 0 unless $create;File::Path::make_path($dir,{mode=>0700})}
    my @s=lstat($dir);
    die 'Unsicheres Undo-Verzeichnis' unless @s && -d _ && !-l _ && $s[4]==$> && !($s[2]&0077);
    return 1;
};
my $validsnap=sub {
    my $v=shift;die 'Konfigurationsformat' unless ref($v) eq 'HASH' && keys(%$v)<512;
    for my $k (keys %$v) {
        die 'Unzulässiges Konfigurationsfeld' unless ($k=~/\AR:(.+)\z/ && $rkey{$1}) || ($k=~/\AA:(.+)\z/ && $attrkey->($1)) || $k eq 'E:.Device_Events';
        $unpack->($v->{$k});
    }
};
my $validate=sub {
    my ($j,$uuid)=@_;
    die 'Undo-Format' unless ref($j) eq 'HASH' && ($j->{version}//0)==1 && ($j->{uuid}//'') eq $uuid && ref($j->{steps}) eq 'ARRAY' && @{$j->{steps}}<=50 && ($j->{cursor}//'')=~/\A\d+\z/ && $j->{cursor}<=@{$j->{steps}};
    for my $s (@{$j->{steps}}) {
        die 'Undo-Schritt' unless ref($s) eq 'HASH' && ($s->{time}//'')=~/\A\d+(?:\.\d+)?\z/ && defined($s->{label}) && !ref($s->{label}) && length($s->{label})<=240 && ref($s->{fields}) eq 'ARRAY';
        $validsnap->($s->{before});$validsnap->($s->{after});
    }
    if ($j->{pending}) {
        die 'Undo-Transaktion' unless ref($j->{pending}) eq 'HASH';
        $validsnap->($j->{pending}{before});
    }
    return $j;
};
my $read=sub {
    my ($dir,$uuid)=@_;my $p=$path->($dir,$uuid);
    return {version=>1,uuid=>$uuid,cursor=>0,steps=>[]} unless $dircheck->($dir,0) && (-e $p || -l $p);
    my @before=lstat($p);
    die 'Undo-Datei unsicher' unless @before && -f _ && !-l _ && $before[4]==$> && $before[3]==1 && !($before[2]&0077) && $before[7]<=33554432;
    sysopen(my $fh,$p,O_RDONLY|O_NOFOLLOW) or die 'Undo-Datei nicht lesbar';
    binmode $fh;
    my @st=stat($fh);
    die 'Undo-Datei geändert' unless @st && $st[0]==$before[0] && $st[1]==$before[1] && $st[7]==$before[7];
    local $/;my $blob=<$fh>;close($fh) or die 'Undo-Lesefehler';
    die 'Undo-Datei unvollständig' unless length($blob// '')==$st[7];
    my $env=$json->decode($blob);
    die 'Undo-Prüfsumme ungültig' unless ref($env) eq 'HASH' && ref($env->{journal}) eq 'HASH' && ($env->{sha256}//'') eq $sha->($env->{journal});
    MSwitch_LegacyCmdUndo($env->{journal}); # MSW_TEMP_CMDATTR nach Pruefsumme
    my $j=$validate->($env->{journal},$uuid);
    for my $step (@{$j->{steps}}) { $canonicalRows->($step->{before});$canonicalRows->($step->{after}) }
    $canonicalRows->($j->{pending}{before}) if $j->{pending};
    return $j;
};
my $write=sub {
    my ($dir,$uuid,$j)=@_;
    $validate->($j,$uuid);$dircheck->($dir,1);
    my $p=$path->($dir,$uuid);
    my $blob=$json->encode({journal=>$j,sha256=>$sha->($j)});
    die 'Undo-Datei zu groß (32 MiB)' if length($blob)>33554432;
    if(-e $p || -l $p){my @s=lstat($p);die 'Undo-Datei unsicher' unless @s && -f _ && !-l _ && $s[4]==$> && $s[3]==1 && !($s[2]&0077)}
    my ($fh,$tmp)=File::Temp::tempfile('.undo-XXXXXXXX',DIR=>$dir,UNLINK=>0);
    my $done=eval {
        binmode $fh;chmod(0600,$tmp) or die 'Undo-Dateirechte';
        print {$fh} $blob or die 'Undo-Schreibfehler';
        $fh->flush && $fh->sync or die 'Undo-Synchronisierung';
        close($fh) or die 'Undo-Abschluss';
        rename($tmp,$p) or die 'Undo-Veröffentlichung';
        # Linux: auch Verzeichniseintrag synchronisieren; auf anderen Systemen
        # kann das Öffnen/Synchronisieren eines Verzeichnisses nicht verfügbar sein.
        if(sysopen(my $df,$dir,O_RDONLY)){eval {$df->sync};close $df}
        1;
    };
    my $err=$@;unless($done){close $fh;unlink $tmp;die $err}
    return 1;
};
my $expected=sub {
    my $j=shift;return undef unless @{$j->{steps}};
    return $j->{cursor}?$j->{steps}[$j->{cursor}-1]{after}:$j->{steps}[0]{before};
};
my $trim=sub {
    my ($j,$limit)=@_;$limit=5 unless defined($limit)&&$limit=~/\A\d+\z/&&$limit>=1&&$limit<=50;
    while (@{$j->{steps}}>$limit) {
        if($j->{cursor}>$limit){shift @{$j->{steps}};--$j->{cursor}}
        else{pop @{$j->{steps}}}
    }
};
my $fields=sub {
    my ($a,$b)=@_;my %k=map {$_=>1}(keys %$a,keys %$b);
    return [sort grep {($a->{$_}//'!') ne ($b->{$_}//'!')} keys %k];
};
my $preview=sub {
    my ($v,$key)=@_;return 'nicht vorhanden' unless defined $v;
    my $text=$unpack->($v);
    $text=~s/[\x00-\x1f\x7f]/ /g;
    return 'leer' if $text eq '';
    return substr($text,0,96).(length($text)>96?'…':'');
};
my $status=sub {
    my ($dir,$uuid,$cur,$limit)=@_;my $j=$read->($dir,$uuid);
    $trim->($j,$limit);
    my $exp=$expected->($j);
    my $conflict=($j->{pending} && !$pendingeq->($j->{pending},$cur)) || ($exp && !$coreeq->($exp,$cur));
    my $cursor=$j->{cursor};my $count=@{$j->{steps}};
    return {undo=>$conflict?0:$cursor,redo=>$conflict?0:$count-$cursor,cursor=>$cursor,total=>$count,
        conflict=>$conflict?1:0,token=>$sha->([$j,$core->($cur)]),
        steps=>[map {my $step=$_; +{time=>$step->{time},label=>$step->{label},fields=>$step->{fields},
            changes=>[map {+{field=>$_,before=>$preview->($step->{before}{$_},$_),after=>$preview->($step->{after}{$_},$_)}}
              grep {/\AR:\.Trigger_device\z/ || /\AA:(?:MSwitch_Expert|MSwitch_Mode|MSwitch_Safemode|disable)\z/} @{$step->{fields}}]}} @{$j->{steps}}],
        pending=>$j->{pending}?1:0};
};
my $begin=sub {
    my ($dir,$uuid,$cur,$limit,$label,$events)=@_;
    my $j=$read->($dir,$uuid);my $exp=$expected->($j);
    die 'Undo: Konfiguration weicht von der Historie ab. Historie prüfen.' if $exp && !$coreeq->($exp,$cur);
    die 'Undo: Unterbrochene Änderung. Historie prüfen.' if $j->{pending} && !$pendingeq->($j->{pending},$cur);
    $j->{pending}={before=>$cur,label=>$label,time=>Time::HiRes::time(),events=>$events?1:0};
    $write->($dir,$uuid,$j);
    return $j;
};
my $finish=sub {
    my ($dir,$uuid,$j,$cur,$limit,$success)=@_;
    my $p=$j->{pending} or die 'Undo-Transaktion fehlt';
    my $before=$p->{before};
    my $f=$fields->($before,$cur);
    # Failed or unchanged requests do not create an undo step. If failed but
    # actually changed, preserve the pre-image/pending journal for recovery.
    die 'Undo: Änderung nicht vollständig bestätigt. Historie prüfen.' if @$f && !$success;
    delete $j->{pending};
    if(@$f){
        splice @{$j->{steps}},$j->{cursor};
        push @{$j->{steps}},{time=>$p->{time},label=>$p->{label},fields=>$f,before=>$before,after=>$cur};
        $j->{cursor}=scalar @{$j->{steps}};
    }
    $trim->($j,$limit);$write->($dir,$uuid,$j);
    return scalar @$f;
};
# Direct jumps are one persistent transaction; intermediate configurations are
# simulated in memory, never installed on the live device.
my $move=sub {
    my ($dir,$uuid,$cur,$limit,$direction,$token,$apply,$wanted)=@_;
    my $j=$read->($dir,$uuid);$trim->($j,$limit);
    my $st=$status->($dir,$uuid,$cur,$limit);
    die 'Undo: Stand geändert. Bitte aktualisieren.' unless ($token//'') eq $st->{token}
        || ($direction ne 'undoGoto' && ($token//'') eq 'confirm');
    die 'Undo: Historie weicht ab.' if $st->{conflict};
    my $cursor=$j->{cursor};my $count=@{$j->{steps}};
    my $goal=$direction eq 'undo'?$cursor-1:$direction eq 'redo'?$cursor+1:$wanted;
    die 'Keine weitere Version' unless defined($goal) && $goal=~/\A\d+\z/ && $goal<=$count && $goal!=$cursor;
    die 'Ungültige Undo-Richtung' unless $direction=~/\A(?:undo|redo|undoGoto)\z/;
    my %target=%$cur;
    while($cursor!=$goal){
        my $back=$goal<$cursor;
        my $step=$j->{steps}[$back?$cursor-1:$cursor];
        my ($from,$to)=$back?@$step{qw(after before)}:@$step{qw(before after)};
        die 'Undo: Zwischenstand der Historie weicht ab.' unless $coreeq->($from,\%target);
        for my $field (@{$step->{fields}}){
            die 'Undo: Eventliste wurde inzwischen verändert.' if $field eq 'E:.Device_Events' && ($target{$field}//'!') ne ($from->{$field}//'!');
            if(exists($to->{$field})){$target{$field}=$to->{$field}}else{delete $target{$field}}
        }
        die 'Undo: Zielstand der Historie stimmt nicht.' unless $coreeq->($to,\%target);
        $cursor+=$back?-1:1;
    }
    my $changed=$fields->($cur,\%target);
    $j->{pending}={before=>$cur,label=>$direction,time=>Time::HiRes::time(),events=>(grep {$_ eq 'E:.Device_Events'} @$changed)?1:0};
    $write->($dir,$uuid,$j);
    $apply->(\%target,$changed) if @$changed;
    delete $j->{pending};
    $j->{cursor}=0+$goal;
    $write->($dir,$uuid,$j);
    return 1;
};
my $decodefields=sub {
    my ($to,$fields)=@_;my %out;
    for my $key (@$fields){$out{$key}=exists($to->{$key})?$unpack->($to->{$key}):undef}
    return \%out;
};
my $purge=sub {
    my ($dir)=@_;return 0 unless $dircheck->($dir,0);
    opendir(my $dh,$dir) or die 'Undo-Verzeichnis nicht lesbar';
    my @names=grep {/\A(?:[a-f0-9]{64}\.json|\.undo-[A-Za-z0-9]{8})\z/} readdir $dh;
    closedir $dh or die 'Undo-Verzeichnis nicht lesbar';
    my @items;
    for my $name (@names){
        my $p=File::Spec->catfile($dir,$name);my @st=lstat($p);
        die 'Unsichere Undo-Datei; Abschalten abgebrochen' unless @st && -f _ && !-l _ && $st[4]==$> && $st[3]==1 && !($st[2]&0077);
        push @items,[$p,$st[0],$st[1]];
    }
    for my $item (@items){
        my @st=lstat($item->[0]);
        die 'Undo-Datei während Löschung geändert' unless @st && $st[0]==$item->[1] && $st[1]==$item->[2] && -f _;
        unlink($item->[0]) or die 'Undo-Datei konnte nicht gelöscht werden';
    }
    if(sysopen(my $df,$dir,O_RDONLY)){eval {$df->sync};close $df}
    return scalar @items;
};
my $api={
    version=>1,attrKey=>$attrkey,snapshot=>$snap,root=>$root,purge=>sub {$purge->($root->())},
    status=>sub {my ($h,$limit)=@_;return $status->($root->(),$h->{FUUID},$snap->($h,1),$limit)},
    begin=>sub {my ($h,$limit,$label,$events)=@_;return $begin->($root->(),$h->{FUUID},$snap->($h,$events),$limit,$label,$events)},
    finish=>sub {my ($h,$j,$limit,$success,$events)=@_;return $finish->($root->(),$h->{FUUID},$j,$snap->($h,$events),$limit,$success)},
    move=>sub {
        my ($h,$limit,$direction,$token,$wanted)=@_;
        return $move->($root->(),$h->{FUUID},$snap->($h,1),$limit,$direction,$token,sub {
            my ($to,$changed)=@_;my $before=$snap->($h,1);
            my $ok=eval {MSwitch_Undo_ApplyFields($h,$decodefields->($to,$changed));my $after=$snap->($h,1);
                die 'Konfiguration konnte nicht verifiziert werden' unless $coreeq->($to,$after) && !grep {$_ eq 'E:.Device_Events' && ($after->{$_}//'!') ne ($to->{$_}//'!')} @$changed;1};
            unless($ok){my $err=$@;eval {MSwitch_Undo_ApplyFields($h,$decodefields->($before,$fields->($before,$snap->($h,1))))};die $err}
        },$wanted);
    },
    reset=>sub {my ($h,$limit,$token)=@_;my $dir=$root->();my $uuid=$h->{FUUID};my $st=$status->($dir,$uuid,$snap->($h,1),$limit);
        die 'Stand geändert' unless $token eq $st->{token};return $write->($dir,$uuid,{version=>1,uuid=>$uuid,cursor=>0,steps=>[]})},
    prune=>sub {
        my ($limit)=@_;my $dir=$root->();return 0 unless $dircheck->($dir,0);
        opendir(my $dh,$dir) or die 'Undo-Verzeichnis nicht lesbar';my @files=grep {/\A[a-f0-9]{64}\.json\z/} readdir $dh;closedir $dh;
        my $changed=0;
        # Only known, current device identities; deleted devices' histories remain untouched.
        for my $h (values %defs){next unless ($h->{TYPE}//'') eq 'MSwitch' && $h->{FUUID};my $p=$path->($dir,$h->{FUUID});next unless -f $p;
            my $j=$read->($dir,$h->{FUUID});next if $j->{pending};my $n=@{$j->{steps}};$trim->($j,$limit);
            if(@{$j->{steps}}!=$n){$write->($dir,$h->{FUUID},$j);++$changed}}
        return $changed;
    },
    jumpSelftest=>sub {
        my $tmp=File::Temp->newdir(CLEANUP=>1);my $dir="$tmp/Undo";my $uuid='jump-regression';
        my $cur={'R:.Trigger_device'=>'bYQ==','E:.Device_Events'=>'bYQ=='};
        for my $v ('bYg==','bYw==','bZA=='){
            my $j=$begin->($dir,$uuid,$cur,5,'Auslöser',1);
            $cur={%$cur,'R:.Trigger_device'=>$v,'E:.Device_Events'=>$v};
            $finish->($dir,$uuid,$j,$cur,5,1);
        }
        my $calls=0;my $apply=sub {$calls++;$cur={%{$_[0]}}};
        my $st=$status->($dir,$uuid,$cur,5);my $old=$st->{token};
        $move->($dir,$uuid,$cur,5,'undoGoto',$old,$apply,0);
        $st=$status->($dir,$uuid,$cur,5);die 'jump 3 to 0' unless $st->{cursor}==0 && $st->{redo}==3 && $calls==1 && $cur->{'R:.Trigger_device'} eq 'bYQ==';
        my $bad=eval {$move->($dir,$uuid,$cur,5,'undoGoto',$old,$apply,2);1};die 'stale token' if $bad || $calls!=1;
        $bad=eval {$move->($dir,$uuid,$cur,5,'undoGoto',$st->{token},$apply,7);1};die 'invalid target' if $bad || $calls!=1;
        $move->($dir,$uuid,$cur,5,'undoGoto',$st->{token},$apply,3);
        $st=$status->($dir,$uuid,$cur,5);die 'jump 0 to 3' unless $st->{cursor}==3 && $calls==2 && $cur->{'R:.Trigger_device'} eq 'bZA==';
        $cur->{ 'E:.Device_Events' }='bZQ==';
        $st=$status->($dir,$uuid,$cur,5);$bad=eval {$move->($dir,$uuid,$cur,5,'undoGoto',$st->{token},$apply,0);1};
        die 'changed event list' if $bad || $calls!=2 || $status->($dir,$uuid,$cur,5)->{cursor}!=3;
        return 1;
    },
    selftest=>sub {
        my $tmp=File::Temp->newdir(CLEANUP=>1);my $dir="$tmp/Undo";my $uuid='undo-regression';my $cur={'R:.Trigger_device'=>'bYQ=='};
        for my $v ('bYg==','bYw==','bZA=='){my $j=$begin->($dir,$uuid,$cur,2,'Auslöser');$cur={'R:.Trigger_device'=>$v};$finish->($dir,$uuid,$j,$cur,2,1)}
        my $s=$status->($dir,$uuid,$cur,2);die 'limit' unless $s->{undo}==2 && $s->{redo}==0;
        $move->($dir,$uuid,$cur,2,'undo',$s->{token},sub {$cur={%{$_[0]}}});
        $s=$status->($dir,$uuid,$cur,2);die 'undo' unless $s->{undo}==1&&$s->{redo}==1&&$cur->{'R:.Trigger_device'} eq 'bYw==';
        $move->($dir,$uuid,$cur,2,'undo',$s->{token},sub {$cur={%{$_[0]}}});
        $s=$status->($dir,$uuid,$cur,2);die 'second undo' unless $s->{undo}==0&&$s->{redo}==2&&$cur->{'R:.Trigger_device'} eq 'bYg==';
        $move->($dir,$uuid,$cur,2,'redo',$s->{token},sub {$cur={%{$_[0]}}});
        $s=$status->($dir,$uuid,$cur,2);die 'first redo' unless $s->{undo}==1&&$s->{redo}==1;
        $move->($dir,$uuid,$cur,2,'redo',$s->{token},sub {$cur={%{$_[0]}}});
        $s=$status->($dir,$uuid,$cur,2);die 'redo' unless $s->{undo}==2&&$cur->{'R:.Trigger_device'} eq 'bZA==';
        my $j=$begin->($dir,$uuid,$cur,2,'noop');$finish->($dir,$uuid,$j,$cur,2,1);
        $s=$status->($dir,$uuid,$cur,2);die 'noop' unless $s->{undo}==2;
        $move->($dir,$uuid,$cur,2,'undo',$s->{token},sub {$cur={%{$_[0]}}});
        $j=$begin->($dir,$uuid,$cur,2,'neu');$cur={'R:.Trigger_device'=>'bZQ=='};$finish->($dir,$uuid,$j,$cur,2,1);
        $s=$status->($dir,$uuid,$cur,2);die 'redo restored' unless $s->{redo}==0;
        $j=$begin->($dir,$uuid,$cur,2,'abbruch');my $before=$cur;$cur={'R:.Trigger_device'=>'bZg=='};
        die 'crash not detected' unless $status->($dir,$uuid,$cur,2)->{conflict};
        die 'preimage not usable' unless !$status->($dir,$uuid,$before,2)->{conflict};
        die 'rename identity' unless -f $path->($dir,$uuid);
        my $other='deleted-device';my $empty={version=>1,uuid=>$other,cursor=>0,steps=>[]};
        $write->($dir,$other,$empty);
        my $unrelated=File::Spec->catfile($dir,'ordinary-backup.txt');open(my $fh,'>',$unrelated) or die 'test';print {$fh} 'keep';close $fh;
        die 'purge all archives' unless $purge->($dir)==2 && !-e $path->($dir,$uuid) && !-e $path->($dir,$other) && -f $unrelated;
        die 'purge idempotence' unless $purge->($dir)==0;
        return 1;
    }
};
return $api;
