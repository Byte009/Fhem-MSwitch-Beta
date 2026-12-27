# Optional trusted compiler and test driver. No user source or generated Perl is loaded here.
package main;
use strict;
use warnings;
use File::Temp ();
use POSIX ();
use JSON::PP ();
use File::Spec ();
my $worker=File::Spec->rel2abs(__FILE__);$worker=~s/Learning\.pm\z/Worker.pl/ or die 'path';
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

