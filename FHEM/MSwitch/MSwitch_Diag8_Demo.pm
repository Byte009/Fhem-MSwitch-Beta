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
    my ($action,$arg,$parse,$render,$ops,$json,$hash,$aid,$workerPath,$submit,$promote)=@_;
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
        $engine=do File::Spec->rel2abs($workerPath);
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
