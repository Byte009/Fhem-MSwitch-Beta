#!/usr/bin/perl
# MSwitch: single-use Linux worker. No FHEM imports, files or persistent state.
use strict;
use warnings;
use JSON::PP ();
use POSIX ();
use Config;
require 'syscall.ph';
die "namespace\n" unless $$==1 && $>==0 && $Config{archname}=~/^aarch64/ && $Config{ptrsize}==8;
my $root=shift or die "root";
my $j=JSON::PP->new->ascii->max_depth(6);
my $raw=do { local $/; <STDIN> };
die "size" unless defined $raw && length($raw)<=32768;
my $job=$j->decode($raw);
my $src=$job->{source};
die "job" unless ref($job->{cases}) eq 'ARRAY' && @{$job->{cases}}<=16 && length($src)<4096;
# Close any inherited descriptors. No host paths survive the private root.
opendir(my $fd,'/proc/self/fd') or die "proc";
my @fds=grep {/^[0-9]+$/ && $_>2} readdir $fd;closedir $fd;
POSIX::close($_) for @fds;
close STDIN;
%ENV=();@ARGV=();
chdir $root && chroot('.') && chdir('/') or die "root";
die "chroot" if -e '/opt/fhem' || -e '/proc' || -e '/usr';
my $caps=pack('L2',0x20080522,0);
my $none="\0"x24;
syscall(&SYS_capset,$caps,$none)==0 or die "caps";
syscall(&SYS_prctl,38,1,0,0,0)==0 or die "privs";
# AArch64 classic seccomp BPF. Permit memory management, pipe output and exit only.
my @allow=(&SYS_write,&SYS_exit,&SYS_exit_group,&SYS_brk,&SYS_mmap,&SYS_munmap,&SYS_mremap,&SYS_mprotect,&SYS_rt_sigreturn,&SYS_rt_sigprocmask,&SYS_futex,&SYS_getpid,&SYS_clock_gettime);
my $ins=sub {pack('SCCL',@_)};
my $filter=$ins->(32,0,0,4).$ins->(21,1,0,0xc00000b7).$ins->(6,0,0,0).$ins->(32,0,0,0);
$filter.=$ins->(21,0,1,$_).$ins->(6,0,0,0x7fff0000) for @allow;
$filter.=$ins->(6,0,0,0x00050001);
my $prog=pack('Sx6P',length($filter)/8,$filter);
syscall(&SYS_prctl,22,2,$prog,0,0)==0 or die "filter";
# Verify the filter is active before compiling anything.
die "filter probe" unless syscall(&SYS_getppid)==-1 && $!{EPERM};
my $fn=eval $src;
die "compile" if $@ || ref($fn) ne 'CODE';
my @out;
for my $c(@{$job->{cases}}){
    die "input" unless ref($c) eq 'ARRAY' && @$c<10;
    my $v=$fn->(@$c);
    die "output" if defined($v) && (ref($v) ne 'ARRAY'||@$v>7||grep {ref($_)||!defined($_)||length($_)>200} @$v);
    push @out,$v;
}
my $result=$j->encode(\@out);
die "limit" if length($result)>4096;
syswrite(STDOUT,$result)==length($result) or die 'pipe';
POSIX::_exit(0);

