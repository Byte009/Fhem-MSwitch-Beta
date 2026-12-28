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
    return $d;
};
my $write=sub {
    my ($file,$d)=@_;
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
        last if @out>=8;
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
