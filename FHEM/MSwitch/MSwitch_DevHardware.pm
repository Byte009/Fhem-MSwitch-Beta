# Optional development hardware permit. No serial number is returned or logged.
package main;
use strict;
use warnings;
use Digest::SHA ();
our @MSwitch_DeveloperHardwareIDs = (); # SHA256 of board serial, not the serial itself
my $fingerprint=sub {
    my $path='/proc/device-tree/serial-number';
    open my $fh,'<:raw',$path or return 0;
    my $n=read($fh,my $serial,129);close $fh;
    return 0 unless defined($n) && $n>=8 && $n<=128;
    $serial=~s/[\x00\r\n]+\z//;
    return 0 unless $serial=~/\A[0-9a-fA-F]{8,32}\z/ && $serial!~/\A0+\z/;
    my $id=Digest::SHA::sha256_hex("MSwitch-dev-board-v1\0".lc($serial));
    return $id;
};
my $id=$fingerprint->();
my $check=sub {return $id && scalar(grep {defined($_) && /^[a-f0-9]{64}$/ && $_ eq $id} @MSwitch_DeveloperHardwareIDs)?1:0};
+{check=>$check};
