# Optional FHEM dispatcher. Only trusted closures run here; generated Perl stays in the namespace worker.
package main;
use strict;
use warnings;
use POSIX ();
use Fcntl qw(F_GETFL F_SETFL O_NONBLOCK F_SETFD FD_CLOEXEC);
use JSON::PP ();
use Time::HiRes ();
my $clock=sub {Time::HiRes::clock_gettime(Time::HiRes::CLOCK_MONOTONIC())};
my $codec=JSON::PP->new->ascii->max_depth(18);
my (@queue,%records,$running,$serial,$armed);
my $sweep=sub {
    for my $id(keys %records){
        delete $records{$id} if ($records{$id}{expires}//1e30)<$clock->();
    }
};
my $finish=sub {
    my ($j,$out,$err)=@_;
    my $cb=delete $j->{done};
    delete @$j{qw(work pipe raw pid)};
    $err='cancelled' if $j->{cancel};
    my $res=eval {$cb->($err?undef:$out,$err)};
    $err||='stale' if $@;
    if($j->{ui}){
        $j->{reply}=$err?MSwitch_UI_JSON({ok=>0,reason=>$err}):$res;
        $j->{expires}=$clock->()+55;
        $j->{state}='done';
    }else{delete $records{$j->{id}}}
};
my $start=sub {
    my ($j)=@_;
    pipe(my $read,my $write) or die 'pipe';
    my $flags=fcntl($read,F_GETFL,0);
    defined($flags) && fcntl($read,F_SETFL,$flags|O_NONBLOCK) or die 'flags';
    my $pid=fork();
    die 'fork' unless defined $pid;
    if(!$pid){
        $SIG{$_}='DEFAULT' for qw(CHLD TERM INT HUP ALRM PIPE);
        POSIX::setpgid(0,0)==0 or POSIX::_exit(1);
        close $read;
        # No inherited client/device connections. Never run FHEM END handlers.
        my $ok=eval {
            opendir(my $fds,'/proc/self/fd') or die 'fds';
            my @fd=grep { /^\d+$/ && $_>2 && $_!=fileno($write) } readdir $fds;
            closedir $fds;
            open my $null, "+<", "/dev/null" or die "null";
            require "syscall.ph";
            # Reserve descriptor numbers so inherited Perl handles cannot alias new files.
            for my $fd(@fd){
                next if $fd==fileno($null);
                POSIX::dup2(fileno($null),$fd)>=0 or die 'dup';
                syscall(&SYS_fcntl,$fd,F_SETFD,FD_CLOEXEC)==0 or die 'cloexec';
            }
            my $buf=$codec->encode([$j->{work}->()]);
            die 'size' if length($buf)>65536;
            while(length $buf){
                my $n=syswrite($write,$buf);
                die 'write' unless $n;
                substr($buf,0,$n,'');
            }
            1;
        };
        POSIX::_exit($ok?0:1);
    }
    close $write;
    $j->{pipe}=$read;
    $j->{pid}=$pid;
    $j->{state}='running';
    $j->{deadline}=$clock->()+$j->{limit};
    $j->{raw}='';
};
my $tick=sub {
    my ($again)=@_;
    MSwitch_Ext_Touch('diag');
    if(my $j=$running){
        my ($done,$err);
        while(1){
            my $n=sysread($j->{pipe},my $s,8192);
            last if !defined($n) && ($!{EAGAIN} || $!{EINTR});
            if(!defined $n){$err='pipe';last}
            if(!$n){$done=1;last}
            $j->{raw}.=$s;
            if(length($j->{raw})>65536){$err='size';last}
        }
        $err='timeout' if $clock->()>$j->{deadline};
        if($err || $done){
            my $pid=$j->{pid};
            if(!$done && $err){kill 9,-$pid}
            waitpid($pid,POSIX::WNOHANG());
            my $x=eval {$codec->decode($j->{raw})};
            $err||='worker' unless ref($x) eq 'ARRAY' && @$x==1;
            $running=undef;
            $finish->($j,$err?undef:$x->[0],$err);
        }
    }
    if(!$running && @queue){
        my $j=shift @queue;
        if($j->{cancel} || $clock->()>$j->{until}){$finish->($j,undef,'timeout')}
        elsif(eval {$start->($j);1}){$running=$j}
        else{$finish->($j,undef,'worker')}
    }
    if($running || @queue){InternalTimer(gettimeofday()+0.035,$again,$again,0)}
    else{$armed=0}
};
+{
 add=>sub {
    my ($work,$done,$ui,$limit)=@_;
    $sweep->();
    die 'queue full' if @queue>=64 || keys(%records)>=96;
    my $id=sprintf('%x-%x-%x',time,++$serial,int(rand(0x7fffffff)));
    my $j=$records{$id}={id=>$id,work=>$work,done=>$done,ui=>$ui,
        state=>'waiting',limit=>$limit||3,until=>$clock->()+45};
    push @queue,$j;
    unless($armed){$armed=1;InternalTimer(gettimeofday()+0.001,$tick,$tick,0)}
    return $id;
 },
 cancel=>sub {
    my $j=$records{$_[0]} or return;
    $j->{cancel}=1 unless $j->{reply};
 },
 poll=>sub {
    $sweep->();
    my ($id,$stop)=@_;
    my $j=$records{$id};
    return MSwitch_UI_JSON({ok=>0,reason=>'expired'}) unless $j && $j->{ui};
    return $j->{reply} if $j->{reply};
    $j->{cancel}=1 if $stop;
    return MSwitch_UI_JSON({ok=>1,pending=>$id,state=>$j->{cancel}?'stopping':$j->{state}});
 },
 busy=>sub {scalar(@queue)+($running?1:0)}
};

