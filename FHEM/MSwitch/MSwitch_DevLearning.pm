# Optional trusted developer package. Isolated lexical scopes; no event hooks.
package main;
use strict;
use warnings;
my $compiler=do {
# Optional trusted compiler and test driver. No user source or generated Perl is loaded here.
package main;
use strict;
use warnings;
use File::Temp ();
use POSIX ();
use JSON::PP ();
use File::Spec ();
my $worker=File::Spec->rel2abs(__FILE__);$worker=~s/DevLearning\.pm\z/PerlWorker.pl/ or die 'path';
my $launch=sub {
    my ($source,$inputs)=@_;
    die 'worker' unless -f $worker && !-l $worker;
    my $root=File::Temp->newdir();
    my $fh=File::Temp->new();
    my $codec=JSON::PP->new->ascii->max_depth(6);
    my $raw=$codec->encode({source=>$source,cases=>$inputs});
    die 'job size' if length($raw)>32768;
    print {$fh} $raw or die 'job';
    seek($fh,0,0) or die 'job seek';
    local $SIG{CHLD}='DEFAULT';
    my $pid=open(my $pipe,'-|');die 'fork' unless defined $pid;
    unless($pid){
        %ENV=(PATH=>'/usr/bin:/bin',LC_ALL=>'C');
        POSIX::dup2(fileno($fh),0)>=0 or POSIX::_exit(120);
        open STDERR,'>','/dev/null' or POSIX::_exit(121);
        chdir '/' or POSIX::_exit(122);
        {no warnings 'exec';
        exec {'/usr/bin/timeout'} '/usr/bin/timeout','-k','0.2','1',
             '/usr/bin/prlimit','--as=67108864','--cpu=1','--core=0','--fsize=0','--nofile=32',
             '/usr/bin/unshare','--user','--map-root-user','--net','--mount','--pid','--fork','--kill-child','--ipc','--uts','--mount-proc','--',
             '/usr/bin/perl','-f',$worker,"$root";}
        POSIX::_exit(123);
    }
    my $data='';
    while(length($data)<=4096){
        my $n=sysread($pipe,my $part,4097);
        next if !defined($n) && $!{EINTR};
        last unless $n;
        $data.=$part;
    }
    my $done=close $pipe;
    die 'isolation' unless $done && length($data) && length($data)<=4096;
    my $out=$codec->decode($data);
    die 'reply' unless ref($out) eq 'ARRAY' && @$out==@$inputs;
    return $out;
};
# Generate a closed transformation from validated token edits. Inputs remain data.
my $build=sub {
    my ($id,$e,$parse,$ops,$json,$hash)=@_;
    die 'id' unless $id=~/\AR_[0-9a-f]{24}\z/;
    my $k=$e->{field};
    my @history=@{$e->{history}||[]};
    die 'examples' unless @history>=2 && @history<=6 && keys(%{$e->{proof}})>=2;
    my (@inputs,@expected,%seen);
    for my $h(@history){
        my $in=$parse->($k,$h->{input});my $out=$parse->($k,$h->{output});
        die 'example' unless $in && $out && $json->($ops->($k,$in,$out)) eq $json->($e->{steps});
        push @inputs,$in;push @expected,$out;
        $seen{$json->([$h->{device},$h->{branch},$h->{cmd},$in,$out])}=1;
    }
    die 'duplicate' unless keys(%seen)>=2;
    my $src="use strict;\nuse warnings;\n# $id / $k\nsub {\n    my (\@v) = \@_;\n    return unless \@v == ".scalar(@{$inputs[0]}).";\n";
    if($k eq 'condition'){
        $src.=$inputs[0][5]=~/^"/ ? '    return unless $v[5] =~ /\A"[A-Za-z0-9_.-]{1,40}"\z/;'."\n" : '    return unless $v[5] =~ /\A-?[0-9]{1,8}(?:\.[0-9]{1,6})?\z/;'."\n";
        for my $i(0,3,4,6){
            my $token=$inputs[0][$i];
            die 'symbol' unless $token=~/\A[():d=<>!eqn]*\z/;
            $src.="    return unless \$v[$i] eq '$token';\n";
        }
    }
    for my $op(@{$e->{steps}}){
        my ($i,$from,$to)=@$op;
        die 'unsafe literal' unless $i=~/\A[0-6]\z/ && $from=~/\A[A-Za-z0-9_.()=-]{0,48}\z/ && $to=~/\A[A-Za-z0-9_.()=-]{0,48}\z/;
        $src.=$k eq 'delay'?"    return unless \$v[$i] =~ /\\A[0-9]\\z/;\n    \$v[$i] = '0'.\$v[$i];\n":"    return unless \$v[$i] eq '$from';\n    \$v[$i] = '$to';\n";
    }
    $src.='    return \@v;'."\n}";
    # A corrected input must no longer match. Reject empty and unrelated input.
    my @bad=@{$inputs[0]}; $bad[$e->{steps}[0][0]]='___invalid___';
    push @inputs,$expected[0],[],\@bad;
    push @expected,undef,undef,undef;
    my $digest=$hash->(join("\0",'worker-v1',$src,$json->(\@inputs),$json->(\@expected),$json->($e->{proof})));
    return {source=>$src,digest=>$digest,inputs=>\@inputs,expected=>\@expected};
};
my $verify=sub {
    my ($job,$json,$extra)=@_;
    my @in=@{$job->{inputs}};
    push @in,$extra if $extra;
    my $out=eval {$launch->($job->{source},\@in)};
    return {ok=>0,reason=>'isolation',passed=>0,total=>scalar @in} unless $out;
    my $actual=$extra?pop @$out:undef;
    my @checks=map {$json->($out->[$_]) eq $json->($job->{expected}[$_])?1:0} 0..$#$out;
    my $passed=grep {$_} @checks;
    return {ok=>($passed==@checks?1:0),passed=>$passed,total=>scalar @checks,checks=>\@checks,actual=>$actual};
};
+{build=>$build,verify=>$verify};


};
my $intel=do {
# Optional development-only synthesis of bounded, data-only rule descriptors.
package main;
use strict;
use warnings;
use JSON::PP ();
use Digest::SHA ();
use File::Spec ();
use File::Temp ();
use IO::Handle ();
use Fcntl qw(O_RDONLY O_NOFOLLOW O_NONBLOCK);
my $codec=JSON::PP->new->canonical->ascii->max_depth(14);
my $json=sub {$codec->encode($_[0])};
my $hash=sub {Digest::SHA::sha256_hex($_[0])};
my $atom=qr/\A[A-Za-z0-9_][A-Za-z0-9_.-]{0,47}\z/;
my $empty=sub {{version=>1,rules=>{},dismissed=>{}}};
my $identity=sub {my $r=shift; 'I_'.substr($hash->($json->([$r->{spec}{family},$r->{spec}{context}||{},$r->{testLabel}//''])),0,24)};
my $version=sub {
    my $r=shift;
    $hash->($json->([2,$r->{spec},$r->{examples},$r->{sources},$r->{except}||[],$r->{testLabel}//'']));
};
my $intelNumbers=sub {
    my ($file,$d)=@_;
    my $base=$file=~/(?:_Demo|\.demo)\.json$/?300000:200000;
    my $n=$d->{lastRuleNumber}//$base;my %used;
    die 'counter' unless $n=~/^\d+$/ && $n>=$base && $n<$base+100000;
    for my $r(values %{$d->{rules}}){
        next unless defined $r->{number};
        die 'number' unless $r->{number}=~/^R(\d+)$/ && $1>$base && $1<=$n && !$used{$1}++;
    }
    for my $id(sort keys %{$d->{rules}}){$d->{rules}{$id}{number}//='R'.(++$n)}
    die 'number limit' if $n>=$base+100000;
    $d->{lastRuleNumber}=$n;
};
my $read=sub {
    my $file=shift;
    return $empty->() unless -e $file || -l $file;
    sysopen(my $fh,$file,O_RDONLY|O_NOFOLLOW|O_NONBLOCK) or die 'intelligence read';
    my @st=stat($fh);
    die 'intelligence file' unless -f $fh && @st && $st[4]==$> && $st[3]==1 && $st[7]<=131072;
    my $buf=do{local $/;<$fh>};close $fh;
    my $d=$codec->decode($buf);
    die 'intelligence format' unless ref($d) eq 'HASH' && ($d->{version}//0)==1 && ref($d->{rules}) eq 'HASH' && keys(%{$d->{rules}})<=24 && ref($d->{dismissed}) eq 'HASH' && keys(%{$d->{dismissed}})<=32;
    for my $id(keys %{$d->{rules}}){
        my $r=$d->{rules}{$id};
        die 'intelligence rule' unless ref($r) eq 'HASH' && ($r->{id}//'') eq $id && $id eq $identity->($r) && $r->{version} eq $version->($r)
            && ref($r->{examples}) eq 'ARRAY' && @{$r->{examples}}>=2 && @{$r->{examples}}<=6
            && ref($r->{sources}) eq 'ARRAY' && @{$r->{sources}}<=12 && ref($r->{except}) eq 'ARRAY' && @{$r->{except}}<=3
            && ($r->{stage}//'')=~/\A(?:recognized|verified|failed|approved|disabled|withdrawn)\z/;
    }
    $intelNumbers->($file,$d);
    return $d;
};
my $write=sub {
    my ($file,$d)=@_;
    $intelNumbers->($file,$d);
    my $payload=$json->($d);die 'intelligence size' if length($payload)>131072;
    my ($vol,$dir)=File::Spec->splitpath($file);
    my $fh=File::Temp->new(DIR=>File::Spec->catpath($vol,$dir,''),TEMPLATE=>'MSwitch_Intelligence_XXXXXX',UNLINK=>1);
    print {$fh} $payload or die 'intelligence write';
    $fh->flush && $fh->sync or die 'intelligence sync';
    close($fh) or die 'intelligence close';
    rename($fh->filename,$file) or die 'intelligence rename';
};
my $specOK=sub {
    my $s=shift;
    return 0 unless ref($s) eq 'HASH';
    if(($s->{family}//'') eq 'comparison'){
        my $c=$s->{context};
        return 0 unless ref($c) eq 'HASH' && ($c->{type}//'')=~$atom && ($c->{reading}//'')=~$atom && ($c->{mod}//'')=~/\A(?::d)?\z/
          && ref($s->{types}) eq 'ARRAY' && @{$s->{types}}>=1 && @{$s->{types}}<=2;
        my %seen;return !(grep {$_!~/\A(?:num|text)\z/ || $seen{$_}++} @{$s->{types}});
    }
    if(($s->{family}//'') eq 'duration'){
        return 0 unless ref($s->{positions}) eq 'ARRAY' && @{$s->{positions}}>=2 && @{$s->{positions}}<=3;
        my %seen;return !(grep {$_!~/\A[012]\z/ || $seen{$_}++} @{$s->{positions}});
    }
    return 0;
};
my $vtype=sub {
    my $v=shift;
    return 'text' if $v=~/\A"[A-Za-z0-9_.-]{1,40}"\z/;
    return 'num' if $v=~/\A-?[0-9]{1,8}(?:\.[0-9]{1,6})?\z/;
    return '';
};
my $predict=sub {
    my ($r,$p,$parse,$context)=@_;
    my $s=$r->{spec};return unless $specOK->($s) && ref($p) eq 'ARRAY';
    my $k=$s->{family} eq 'comparison'?'condition':'delay';
    for my $x(@{$r->{except}||[]}){
        my $q=$parse->($k,$x);
        return if $q && $json->($q) eq $json->($p);
    }
    my @v=@$p;
    if($k eq 'condition'){
        my $c=$s->{context};
        return unless @v==7 && $v[1]=~$atom && $v[2] eq $c->{reading} && $v[3] eq $c->{mod}
          && (($v[0] eq '' && $v[6] eq '') || ($v[0] eq '(' && $v[6] eq ')')) && $v[4] eq '=';
        return if defined($context) && $context ne $c->{type};
        my $t=$vtype->($v[5]);return unless $t && grep {$_ eq $t} @{$s->{types}};
        $v[4]=$t eq 'text'?'eq':'==';
    }else{
        return unless @v==3 && !grep {$_!~/\A[0-9]{1,2}\z/} @v;
        return unless $v[1]=~/\A[0-5]?[0-9]\z/ && $v[2]=~/\A[0-5]?[0-9]\z/;
        my %allowed=map {$_=>1} @{$s->{positions}};my $n=0;
        for my $i(0..2){
            next if length($v[$i])==2;
            return unless $allowed{$i};$v[$i]='0'.$v[$i];$n++;
        }
        return unless $n;
    }
    return \@v;
};
my $sourceOK=sub {
    my ($db,$id)=@_;
    if($id=~/\AR_[a-f0-9]{24}\z/){
        my $e=$db->{patterns}{$id} or return 0;
        return !$e->{testLabel} && !$e->{disabled} && !($db->{memory}{$e->{field}}||{})->{disabled}
          && keys(%{$e->{proof}||{}})>=2 && !($e->{rejected}||$e->{returned}||$e->{errors});
    }
    if($id=~/\Adelay_pad_(?:hour|minute|second)\z/){
        my $e=$db->{memory}{$id}||{};
        return !($db->{memory}{delay}||{})->{disabled} && !$e->{disabled} && !($e->{rejected}||$e->{returned}) && @{$db->{rules}{$id}{examples}||[]}>=2;
    }
    return 0;
};
my $eligible=sub {
    my ($db,$r)=@_;
    return 0 if ($db->{memory}{$r->{spec}{family} eq 'comparison'?'condition':'delay'}||{})->{disabled};
    return 1 if $r->{testLabel};
    return @{$r->{sources}} && !(grep {!$sourceOK->($db,$_)} @{$r->{sources}});
};
my $derive=sub {
    my ($db,$context,$parse,$demo)=@_;
    my (%cmp,%delay);
    my $add=sub {
        my ($kind,$hist,$id)=@_;
        for my $h(@$hist){
            next unless ref($h) eq 'HASH';
            my ($p,$q)=map {scalar $parse->($kind,$_)} @$h{qw(input output)};
            next unless $p && $q;
            my $ex={map {$_=>substr(($h->{$_}//''),0,180)} qw(device branch input output cmd)};
            $ex->{source}=$id;
            if($kind eq 'condition'){
                next unless @$p==7 && @$q==7 && $p->[4] eq '=' && (($p->[0] eq '' && $p->[6] eq '')||($p->[0] eq '(' && $p->[6] eq ')'));
                my $t=$vtype->($p->[5]);next unless $t && $q->[4] eq ($t eq 'text'?'eq':'==');
                my @copy=@$p;$copy[4]=$q->[4];next unless $json->(\@copy) eq $json->($q);
                my $type=$context->($p->[1],$p->[2]);next unless defined($type) && $type=~$atom;
                my $ctx={type=>$type,reading=>$p->[2],mod=>$p->[3]};my $g=$cmp{$json->($ctx)}||={ctx=>$ctx};
                push @{$g->{$t}},$ex;
            }elsif($kind eq 'delay'){
                next unless @$p==3 && @$q==3;
                my @pos;
                for my $i(0..2){
                    next if $p->[$i] eq $q->[$i];
                    push @pos,$i if length($p->[$i])==1 && $q->[$i] eq '0'.$p->[$i];
                }
                next unless @pos && !(grep {length($_)!=2} @$q);
                my @cp=@$p;$cp[$_]='0'.$cp[$_] for @pos;next unless $json->(\@cp) eq $json->($q);
                push @{$delay{$_}},$ex for @pos;
            }
        }
    };
    for my $id(sort keys %{$db->{patterns}||{}}){
        next unless $sourceOK->($db,$id);
        my $e=$db->{patterns}{$id};next unless $e->{field}=~/\A(?:condition|delay)\z/;
        $add->($e->{field},$e->{history}||[],$id);
    }
    for my $id(qw(delay_pad_hour delay_pad_minute delay_pad_second)){
        next unless $sourceOK->($db,$id);
        $add->('delay',$db->{delayHistory}{$id}||[],$id);
    }
    my $unique=sub {my %seen; [grep {!$seen{$json->([@$_{qw(device branch cmd input output)}])}++} @{$_[0]||[]}]};
    my @out;
    my $new=sub {
        my ($spec,$ex,$label)=@_;
        my %src;my $r={spec=>$spec,examples=>$ex,sources=>[sort grep {!$src{$_}++} map {$_->{source}} @$ex],except=>[],stage=>'recognized',accepted=>0,rejected=>0,revisionCount=>1};
        $r->{testLabel}=$label if $demo;
        $r->{id}=$identity->($r);$r->{version}=$version->($r);
        push @out,$r;
    };
    for my $key(sort keys %cmp){
        my $g=$cmp{$key};my (@types,@ex);
        for my $t(qw(num text)){
            my $list=$unique->($g->{$t});next unless @$list>=2;
            push @types,$t;push @ex,@$list[0,1];
        }
        next unless @types;
        $new->({family=>'comparison',context=>$g->{ctx},types=>\@types},\@ex,'TESTREGEL_INTELLIGENZ_VERGLEICH');
        last if @out>=(!$demo && main::ReadingsVal('MSwitch_Config','MSwitch_LearningProfile','standard') eq 'aggressive'?23:8);
    }
    my (@pos,@ex);
    for my $i(0..2){
        my $list=$unique->($delay{$i});next unless @$list>=2;
        push @pos,$i;push @ex,@$list[0,1];
    }
    if(@pos>=2){my $u=$unique->(\@ex);$new->({family=>'duration',positions=>\@pos},$u,'TESTREGEL_INTELLIGENZ_ZEIT')}
    return \@out;
};
my $merge=sub {
    my ($d,$proposals,$demo)=@_;
    my %seen;
    for my $r(@$proposals){
        my $id=$r->{id};$seen{$id}=1;my $prior=$d->{rules}{$id};
        if($prior){
            $r->{except}=$prior->{except};
            $r->{version}=$version->($r);
            if($prior->{version} eq $r->{version}){
                if($prior->{stage} eq 'withdrawn'){$prior->{stage}='recognized';delete $prior->{test}}
                next;
            }
            @$r{qw(accepted rejected)}=@$prior{qw(accepted rejected)};
            $r->{number}=$prior->{number};
            $r->{revisionCount}=($prior->{revisionCount}||1)+1;
            $r->{previousVersion}=$prior->{version};
        }
        next if !$prior && ($d->{dismissed}{$id}//'') eq $r->{version};
        next if !$prior && keys(%{$d->{rules}})>=24;
        $d->{rules}{$id}=$r;
    }
    for my $id(keys %{$d->{rules}}){
        my $r=$d->{rules}{$id};
        next if $seen{$id} || (!$demo && $r->{testLabel});
        $r->{stage}='withdrawn';delete $r->{test};
    }
    return $d;
};
my $build=sub {
    my ($r,$parse)=@_;
    my $s=$r->{spec};die 'candidate spec' unless $specOK->($s) && $r->{id} eq $identity->($r) && $r->{version} eq $version->($r);
    my $k=$s->{family} eq 'comparison'?'condition':'delay';
    my $src="use strict;\nuse warnings;\n# $r->{id} / ".substr($r->{version},0,12)."\nsub {\n    my (\@v)=\@_;\n";
    my $quote=sub {my $v=shift;die 'unsafe token' unless defined($v) && $v=~/\A[A-Za-z0-9_.():"=<>! -]{0,100}\z/;return "'".$v."'"};
    if($k eq 'condition'){
        my $c=$s->{context};my $rd=$quote->($c->{reading});my $mod=$quote->($c->{mod});
        $src.='    return unless @v == 7 && $v[1] =~ /\A[A-Za-z0-9_][A-Za-z0-9_.-]{0,47}\z/ && $v[4] eq "=";'. "\n";
        $src.='    return unless $v[2] eq '.$rd.' && $v[3] eq '.$mod.';'. "\n";
        $src.='    return unless ($v[0] eq "" && $v[6] eq "") || ($v[0] eq "(" && $v[6] eq ")");'."\n";
    }else{
        $src.='    return unless @v == 3 && !grep { $_ !~ /\A[0-9]{1,2}\z/ } @v;'. "\n";
        $src.='    return unless $v[1]=~/\A[0-5]?[0-9]\z/ && $v[2]=~/\A[0-5]?[0-9]\z/;'. "\n";
    }
    for my $x(@{$r->{except}}){
        my $p=$parse->($k,$x) or die 'exception';
        $src.='    return if '.join(' && ',map {'$v['.$_.'] eq '.$quote->($p->[$_])} 0..$#$p).";\n";
    }
    if($k eq 'condition'){
        my %types=map {$_=>1} @{$s->{types}};
        $src.='    if ($v[5] =~ /\A"[A-Za-z0-9_.-]{1,40}"\z/) { '.($types{text}?'$v[4]="eq";':'return;').' }'. "\n";
        $src.='    elsif ($v[5] =~ /\A-?[0-9]{1,8}(?:\.[0-9]{1,6})?\z/) { '.($types{num}?'$v[4]="==";':'return;').' } else { return; }'. "\n";
    }else{
        my %pos=map {$_=>1} @{$s->{positions}};
        $src.='    my $n=0;'."\n";
        for my $i(0..2){$src.='    if(length($v['.$i.'])==1){ '.($pos{$i}?'$v['.$i.']="0".$v['.$i.'];$n++;':'return;').' }'."\n"}
        $src.='    return unless $n;'."\n";
    }
    $src.='    return \@v;'."\n}";
    my (@inputs,@expected,@labels);
    my $case=sub {my ($p,$q,$label)=@_; for my $x(@{$r->{except}}){my $z=$parse->($k,$x);if($z && $json->($z) eq $json->($p)){$q=undef;$label='Ausnahme aus Rueckmeldung';last}} die 'test limit' if @inputs>=15;push @inputs,$p;push @expected,$q;push @labels,$label};
    for my $ex(@{$r->{examples}}){
        my ($p,$q)=map {scalar $parse->($k,$_)} @$ex{qw(input output)};
        die 'example' unless $p && $q;
        my $actual=$predict->($r,$p,$parse,undef);
        die 'contradictory example' if $actual && $json->($actual) ne $json->($q);
        $case->($p,$actual?$q:undef,$actual?'Bestaetigtes Beispiel':'Ausnahme aus Rueckmeldung');
    }
    if($k eq 'condition'){
        my $c=$s->{context};my %types=map {$_=>1} @{$s->{types}};
        for my $pair(['num','17','=='],['text','"neu"','eq']){
            my ($t,$v,$operator)=@$pair;
            my $p=['(','MSW_Int_Probe',$c->{reading},$c->{mod},'=',$v,')'];
            my @q=@$p;$q[4]=$operator;
            $case->($p,$types{$t}?\@q:undef,$types{$t}?'Neues Beispiel / Klammern':'Nicht gelernter Vergleichstyp');
        }
        $case->(['','MSW_Int_Probe',$c->{reading},$c->{mod},'eq','"neu"',''],undef,'Bereits korrekt');
        $case->(['','MSW_Int_Probe',$c->{reading},$c->{mod},'=','"neu"',')'],undef,'Falsche Klammern');
        my $wrong=$c->{reading} eq 'other'?'another':'other';
        $case->(['','MSW_Int_Probe',$wrong,$c->{mod},'=','"neu"',''],undef,'Anderes Reading');
    }else{
        my %pos=map {$_=>1} @{$s->{positions}};
        my @p=map {$pos{$_}?'7':'17'} 0..2;
        $case->(\@p,[map {length($_)==1?'0'.$_:$_} @p],'Kombination mehrerer Zeitkorrekturen');
        $case->(['01','02','03'],undef,'Bereits korrekt');
        $case->(['1','60','3'],undef,'Ungueltige Minuten');
        $case->(['1','2','99'],undef,'Ungueltige Sekunden');
        if(@{$s->{positions}}<3){my @q=map {$pos{$_}?'12':'1'} 0..2;$case->(\@q,undef,'Nicht belegte Position')}
    }
    $case->([],undef,'Leere Eingabe');
    for my $x(@{$r->{except}}){$case->($parse->($k,$x),undef,'Abgelehnter Vorschlag')}
    return {source=>$src,inputs=>\@inputs,expected=>\@expected,labels=>\@labels,digest=>$hash->($json->([2,$r->{version},$src,\@inputs,\@expected]))};
};
my $demoData=sub {
    my $db={patterns=>{},memory=>{}};
    my $i=0;
    for my $case(
        ['condition','[MSW_TESTREGEL_Ziel:state] = "on"','[MSW_TESTREGEL_Ziel:state] eq "on"','[MSW_TESTREGEL_Ziel:state] = "off"','[MSW_TESTREGEL_Ziel:state] eq "off"'],
        ['condition','[MSW_TESTREGEL_Ziel:state] = 4','[MSW_TESTREGEL_Ziel:state] == 4','[MSW_TESTREGEL_Ziel:state] = 8','[MSW_TESTREGEL_Ziel:state] == 8'],
        ['delay','1:20:30','01:20:30','2:20:30','02:20:30'],
        ['delay','01:2:30','01:02:30','01:3:30','01:03:30'],
        ['delay','01:20:3','01:20:03','01:20:4','01:20:04']){
        my ($field,$a,$b,$c,$d)=@$case;my $id='R_'.sprintf('%024x',++$i);
        $db->{patterns}{$id}={field=>$field,proof=>{A=>1,B=>2},history=>[
            {device=>'TESTREGEL_A',branch=>'Testzweig',cmd=>1,input=>$a,output=>$b},
            {device=>'TESTREGEL_B',branch=>'Testzweig',cmd=>1,input=>$c,output=>$d}]};
    }
    return $db;
};
my $feedback=sub {
    my ($file,$id,$answer,$input,$parse)=@_;
    my $d=$read->($file);my $r=$d->{rules}{$id} or return 0;
    return 0 unless $r->{stage} eq 'approved';
    if($answer eq 'accepted'){$r->{accepted}++}
    elsif($answer eq 'rejected'){
        $r->{rejected}++;
        my $k=$r->{spec}{family} eq 'comparison'?'condition':'delay';
        my $p=$parse->($k,$input);
        if($p && @{$r->{except}}<3 && !grep {$_ eq $input} @{$r->{except}}){
            push @{$r->{except}},$input;
            $r->{previousVersion}=$r->{version};$r->{version}=$version->($r);$r->{revisionCount}++;
            $r->{stage}='recognized';delete $r->{test};
        }else{$r->{stage}='disabled'}
    }else{return 0}
    $write->($file,$d);return 1;
};
+{read=>$read,write=>$write,derive=>$derive,merge=>$merge,build=>$build,predict=>$predict,eligible=>$eligible,demoData=>$demoData,feedback=>$feedback,json=>$json};

};
my $controller=do {
# Optional development controller; no runtime event hooks and no generated source in FHEM.
package main;
use strict;
use warnings;
+sub {
    my ($intel,$verify,$submit,$parse,$context,$ruleRead,$rulePath,$path,$allowed,$json,$busy)=@_;
    my $manage=sub {
        my ($demo,$action,$token)=@_;
        die 'developer hardware or mode locked' unless $allowed->($demo);
        my $file=$path->($demo);my $d=$intel->{read}->($file);
        if($action eq 'panel'){
            my @cards;
            for my $r(map {$d->{rules}{$_}} sort keys %{$d->{rules}}){
                my $job=eval {$intel->{build}->($r,$parse)};
                my $db=$ruleRead->($rulePath->());
                push @cards,{%$r,source=>$job?$job->{source}:'',eligible=>$intel->{eligible}->($db,$r)?1:0};
            }
            return MSwitch_UI_JSON({ok=>1,cards=>\@cards});
        }
        if($action eq 'scan' || $action eq 'auto'){
            my $sourceFile=$rulePath->();my $source=$demo?$intel->{demoData}->():$ruleRead->($sourceFile);
            my $stamp=$json->($source);my $old=$json->($d);
            return $submit->(sub {$intel->{derive}->($source,$demo?sub{'dummy'}:$context,$parse,$demo)},sub {
                my ($out,$err)=@_;
                die 'scan failed' if $err || ref($out) ne 'ARRAY';
                die 'stale' if !$allowed->($demo) || $busy->() || $json->($intel->{read}->($file)) ne $old;
                die 'evidence changed' if !$demo && $json->($ruleRead->($sourceFile)) ne $stamp;
                $intel->{merge}->($d,$out,$demo);$intel->{write}->($file,$d);
                return MSwitch_UI_JSON({ok=>1,count=>scalar(@$out)});
            },$action eq 'scan'?1:0,12);
        }
        die 'token' unless ($token//'')=~/\A(I_[0-9a-f]{24})\.([0-9a-f]{64})\z/;
        my ($id,$ver)=($1,$2);my $r=$d->{rules}{$id} or die 'gone';
        die 'stale' unless $r->{version} eq $ver;
        if($action eq 'delete' || $action eq 'disable'){
            if($action eq 'delete'){
                delete $d->{dismissed}{(sort keys %{$d->{dismissed}})[0]} if keys(%{$d->{dismissed}})>=32;
                $d->{dismissed}{$id}=$ver;delete $d->{rules}{$id};
            }else{$r->{stage}='disabled';delete $r->{test}}
            $intel->{write}->($file,$d);
            return MSwitch_UI_JSON({ok=>1});
        }
        die 'action' unless $action=~/\A(?:test|approve|promote)\z/;
        die 'promote' if $action eq 'promote' && (!$demo || !$allowed->(0));
        my $job=$intel->{build}->($r,$parse);
        die 'review' if $action ne 'test' && (!(($r->{test}||{})->{ok}) || ($r->{test}{digest}//'') ne $job->{digest} || $r->{stage} ne ($action eq 'approve'?'verified':'approved'));
        my $stamp=$json->($d);my $sourceFile=$rulePath->();my $liveFile=$path->(0);
        return $submit->(sub {$verify->($job)},sub {
            my ($res,$err)=@_;
            die 'worker' if $err || !$res;
            die 'stale' if !$allowed->($demo) || $busy->() || $json->($intel->{read}->($file)) ne $stamp;
            my $db=$ruleRead->($sourceFile);
            die 'evidence withdrawn' unless $intel->{eligible}->($db,$r);
            my $test={%$res,digest=>$job->{digest},labels=>$job->{labels},at=>time};delete $test->{actual};
            if($action eq 'promote' && $res->{ok}){
                die 'mode locked' unless $allowed->(0);
                my $live=$intel->{read}->($liveFile);
                die 'already present' if exists $live->{rules}{$id} || keys(%{$live->{rules}})>=24;
                $live->{rules}{$id}={%$r,stage=>'approved',test=>$test};delete $live->{rules}{$id}{number};delete $live->{dismissed}{$id};
                $intel->{write}->($liveFile,$live);
            }else{
                $r->{test}=$test;
                $r->{stage}=$res->{ok}?($action eq 'approve'?'approved':'verified'):'failed';
                $intel->{write}->($file,$d);
            }
            return MSwitch_UI_JSON({ok=>1,test=>$test});
        },1,12);
    };
    return $manage;
};

};
my $demo=do {
# TEMPORARY TESTREGEL_DEMO. Isolated teaching workflow; never read by production learning.
package main;
use strict;
use warnings;
use JSON::PP ();
use File::Spec ();
use File::Temp ();
use IO::Handle ();
use Fcntl qw(O_RDONLY O_NOFOLLOW O_NONBLOCK);
sub {
    my ($action,$arg,$parse,$render,$ops,$json,$hash,$aid,$compiler,$submit,$promote)=@_;
    my $file=File::Spec->catfile(AttrVal('global','modpath','.'),'log','MSwitch_TESTREGEL_Demo.json');
    my $codec=JSON::PP->new->canonical->ascii->max_depth(10);
    my $read=sub {
        return {} unless -e $file || -l $file;
        sysopen(my $fh,$file,O_RDONLY|O_NOFOLLOW|O_NONBLOCK) or die 'demo read';
        my @st=stat($fh);
        die 'demo file' unless -f $fh && $st[4]==$> && $st[3]==1 && $st[7]<=16384;
        my $buf=do {local $/; <$fh>}; close $fh;
        my $d=$codec->decode($buf);
        die 'demo data' unless ref($d) eq 'HASH' && !grep {$_ ne 'literal' && $_ ne 'perl'} keys %$d;
        return $d;
    };
    my $write=sub {
        my $d=shift;
        my ($vol,$dir)=File::Spec->splitpath($file);
        my $fh=File::Temp->new(DIR=>File::Spec->catpath($vol,$dir,''),TEMPLATE=>'MSwitch_TESTREGEL_XXXXXX',UNLINK=>1);
        print {$fh} $codec->encode($d) or die 'demo write';
        $fh->flush && $fh->sync or die 'demo sync';
        close($fh) or die 'demo close';
        rename($fh->filename,$file) or die 'demo rename';
    };
    my $d=$read->();
    my $revision=$hash->($codec->encode($d));
    my $target='MSW_TESTREGEL_Ziel';
    my @history=map {my ($name,$v)=@$_; {device=>$name,branch=>'Testzweig',cmd=>1,input=>'['.$target.':state] = "'.$v.'"',output=>'['.$target.':state] eq "'.$v.'"'}} (['TESTREGEL_A','on'],['TESTREGEL_B','off']);
    my $sample='['.$target.':state] = "open"';
    my $wanted='['.$target.':state] eq "open"';
    my $e={field=>'condition',scope=>substr($hash->('TESTREGEL_DEMO_PERL'),0,24),code=>'VERGLEICH_FORMAT',
        input=>$history[0]{input},output=>$history[0]{output},history=>\@history,
        proof=>{map {substr($hash->($_->{device}."\0".$_->{input}),0,24)=>$_->{device}} @history},
        steps=>$ops->('condition',$parse->('condition',$history[0]{input}),$parse->('condition',$history[0]{output})),
        map {$_=>0} qw(disabled accepted rejected returned errors checked)};
    my $engine;my $job;
    my $build=sub {
        return $job if $job;
        $engine=$compiler->();
        die 'demo engine' unless ref($engine) eq 'HASH';
        $job=$engine->{build}->($aid->($e),$e,$parse,$ops,$json,$hash);
        return $job;
    };
    my $panel=sub {
        my @cards;
        for my $k(qw(literal perl)){
            next unless exists $d->{$k};
            my $r={key=>$k,%{$d->{$k}}};
            if($k eq 'literal'){
                @$r{qw(id before after sample wanted)}=('TESTREGEL_BEDINGUNG_1','1 == 1','"eins" eq "eins"','1 == 1','"eins" eq "eins"');
            }else{
                @$r{qw(id before after sample wanted history)}=('TESTREGEL_PERL_1',$e->{input},$e->{output},$sample,$wanted,\@history);
                $r->{generatorId}=$aid->($e);
                $r->{source}=eval {$build->()->{source}}//'';
            }
            push @cards,$r;
        }
        return MSwitch_UI_JSON({ok=>1,cards=>\@cards,revision=>$hash->($codec->encode($d))});
    };
    return $panel->() if ($action//'') eq 'panel';
    die 'demo argument' unless defined($arg) && $arg=~/\A(literal|perl)\.([a-f0-9]{64})\z/ && $2 eq $revision;
    my $k=$1;
    my $r=$d->{$k} or die 'demo removed';
    my $stage=$r->{stage}//'';
    if($action eq 'promote'){
        die 'demo not approved' unless $stage=~/\A(?:approved|applied)\z/ && $r->{test}{ok};
        return $promote->($k,$e,sub {$hash->($codec->encode($read->())) eq $revision});
    }
    if($action eq 'delete'){
        delete $d->{$k};$write->($d);return $panel->();
    }
    die 'demo action' unless $action=~/\A(?:test|approve|apply)\z/;
    die 'demo stage' if ($action eq 'approve' && $stage ne 'verified') || ($action eq 'apply' && $stage!~/\A(?:approved|applied)\z/);
    if($k eq 'literal'){
        my $rewrite=sub {my $x=shift;return $x eq '1 == 1' ? '"eins" eq "eins"' : undef};
        my @checks=($rewrite->('1 == 1') eq '"eins" eq "eins"',!defined($rewrite->('1 == 2')),!defined($rewrite->('"eins" eq "eins"')));
        $r->{test}={ok=>1,passed=>scalar(grep {$_} @checks),total=>scalar @checks};
        $r->{stage}=$action eq 'test'?'verified':$action eq 'approve'?'approved':'applied';
        $r->{result}=$rewrite->('1 == 1') if $action eq 'apply';
        $write->($d);return $panel->();
    }
    $build->();
    my $extra=$action eq 'apply'?$parse->('condition',$sample):undef;
    return $submit->(sub {$engine->{verify}->($job,$json,$extra)},sub {
        my ($result,$err)=@_;
        return if $err;
        $d=$read->();
        die 'demo changed' unless $hash->($codec->encode($d)) eq $revision;
        $r=$d->{$k} or die 'demo removed';
        if($extra){
            my $actual=$result->{actual};
            my $out=$actual && ref($actual) eq 'ARRAY' ? $render->('condition',$actual) : '';
            $result->{ok}=0 unless $out eq $wanted;
            $r->{result}=$out if $result->{ok};
        }
        $r->{test}={map {$_=>$result->{$_}} qw(ok passed total reason)};
        $r->{stage}=!$result->{ok}?'failed':$action eq 'test'?'verified':$action eq 'approve'?'approved':'applied';
        $write->($d);
        return $panel->();
    },1);
};

};
+{compiler=>$compiler,intel=>$intel,controller=>$controller,demo=>$demo};
