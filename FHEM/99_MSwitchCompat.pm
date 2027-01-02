package main;
use strict;
use warnings;
our (%defs,%data,%attr,$init_done);
# Unabhängig vom ausgetauschten 98_MSwitch.pm. Keine dauerhafte Gerätedefinition.
sub MSwitchCompat_Initialize {
    RemoveInternalTimer('MSwitchCompat');
    InternalTimer(gettimeofday()+1,'MSwitchCompat_Start','MSwitchCompat',0);
}
sub MSwitchCompat_Map {
    return (auto=>'Autobackup',time=>'zeit',days=>'daysformat',
        map {($_,$_)} qw(MSwitch_Komment MSwitch_rename MSwitch_Undo MSwitch_UndoLimit MSwitch_ActiveCorrection MSwitch_SelectTouch MSwitch_TouchSensitivity));
}
sub MSwitchCompat_Mirror {
    my ($v)=@_;
    my $n='MSwitch_Config';
    my $h=$defs{$n};
    return unless $h && $h->{TYPE} eq 'MSwitch' && ReadingsVal($n,'.msconfig',0) eq '1';
    my %map=MSwitchCompat_Map();
    for my $k(keys %map){
        next unless defined $v->{$k} && !ref $v->{$k};
        readingsSingleUpdate($h,$map{$k},$v->{$k},0) if ReadingsVal($n,$map{$k},'') ne $v->{$k};
    }
    if(($v->{days}//'')=~/^[1-7]+$/){
        my @week=qw(- Montag Dienstag Mittwoch Donnerstag Freitag Samstag Sonntag);
        my $days=join(',',map {$week[$_]} split //,$v->{days});
        readingsSingleUpdate($h,'days',$days,0) if ReadingsVal($n,'days','') ne $days;
    }
}
sub MSwitchCompat_Read {
    my ($p)=@_;
    die "Konfigurationsdatei ungültig" unless -f $p && !-l $p && -s $p<65536;
    open my $f,'<:raw',$p or die $!;
    local $/;require JSON;
    return JSON->new->decode(<$f>);
}
sub MSwitchCompat_Index {
    return unless ($data{MSwitch}{version}//'') =~ /^7\./;
    %main::ntfyHash=();
    main::createNtfyHash();
}
sub MSwitchCompat_Old {
    my ($v,$path,$ver)=@_;
    my $n='MSwitch_Config';
    my ($probe)=grep {$_ ne $n && $defs{$_}{TYPE} eq 'MSwitch'} sort keys %defs;
    if(!$defs{$n} && $probe){
        die 'Für diesen Stand bitte das versionsgleiche Config-Device manuell installieren' unless $ver eq '7.8' || $ver eq '8.0.33';
        my $major=substr($ver,0,1);
        my $file='www/MSwitch/MSwitch_Conf.txt';
        my $template="FHEM/MSwitch/Config-v$major.txt";
        require Digest::SHA;
        my $want=$major==7?'8e07efd2772826fc77d55f4da0c0e28ac0ddcd9acbbb6839251f81a71d0682ef':'699dd85c5dac9122f17e1533999f1922a38332117c5a8d8f019aeeb00d49dcc0';
        my $link=0;
        if(!-e $file && !-l $file){
            require Cwd;
            die "Vorlage fehlt" unless -f $template;
            symlink(Cwd::abs_path($template),$file) or die "Vorlage fehlt: $!";
            $link=1;
        }
        my $ok=eval {
            open my $f,'<:raw',$file or die $!;
            die "Abweichende Config-Vorlage, bitte manuell prüfen" unless Digest::SHA->new(256)->addfile($f)->hexdigest eq $want;
            my $msg=CommandSet(undef,"$probe createconf");
            die ($msg||'Installation fehlgeschlagen') unless ReadingsVal($n,'.msconfig',0) eq '1';
            1;
        };
        my $err=$@;
        unlink $file if $link && -l $file;
        die $err unless $ok;
    }
    die 'Kein gültiges Config-Device' unless $defs{$n} && $defs{$n}{TYPE} eq 'MSwitch' && ReadingsVal($n,'.msconfig',0) eq '1';
    my $marker="$path.legacy";
    if(!-e $marker || !defined ReadingsVal($n,'MSwitchCompatStamp',undef)){
        MSwitchCompat_Mirror($v);
        if($ver=~/^8/ && defined $v->{logMB}){
            CommandAttr(undef,"$n MSwitch_LogMaxMB $v->{logMB}");
        }
        require File::Temp;
        my $tmp=File::Temp->new(TEMPLATE=>"$marker.XXXXXX");
        my $stamp=time.'-'.$$;
        readingsSingleUpdate($defs{$n},'MSwitchCompatStamp',$stamp,0);
        print {$tmp} JSON->new->canonical->ascii->encode({stamp=>$stamp,version=>$ver,values=>$v}) or die $!;
        close($tmp) or die $!;
        rename($tmp->filename,$marker) or die $!;
    }
    main::MSwitch_Set_ReloadTimer($defs{$n},$n,'reload_timer') if defined &main::MSwitch_Set_ReloadTimer;
}
sub MSwitchCompat_Start {
    my $ver=$data{MSwitch}{version}//'';
    return unless $init_done && $ver=~/^[78]\./ && !defined &main::MSwitch_Config2;
    return unless grep {($_->{TYPE}//'') eq 'MSwitch'} values %defs;
    my $p=AttrVal('global','modpath','.').'/log/MSwitch_Config.json';
    return unless -f $p;
    eval {
        my $doc=MSwitchCompat_Read($p);
        die 'Ungültiges Schema' unless $doc->{schema} eq '2' && ref($doc->{values}) eq 'HASH';
        MSwitchCompat_Old($doc->{values},$p,$ver);
    };
    Log3('global',1,"MSwitch Versionswechsel: $@") if $@;
    if($ver=~/^7\./){
        MSwitchCompat_Index();
        InternalTimer(gettimeofday()+5,'MSwitchCompat_Index','MSwitchCompat',0);
    }
}
1;

