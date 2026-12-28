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
                $live->{rules}{$id}={%$r,stage=>'approved',test=>$test};delete $live->{dismissed}{$id};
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
