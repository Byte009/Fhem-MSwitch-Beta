# 98_MSwitch.pm
#
# copyright Thomas Pause ########################################
#
# 98_MSwitch.pm
#  
#################################################################
#
# MSwitchtoggle Suchmuster ab V3 [Befehl 1,Befehl 2,Befehl 3]:[1,2,3]:[reading]
#                                [auszuführender Befehl]:[Inhalt reading]:[Name des readings]
#
#################################################################
# bv
#l
# Todo's:
#          	CommandSet() statt fhem()
#          	del_repeats mehrfach - in sub auslager
#			event EVENTFULL nur nach aktivierung im frontend auf 1 setzen
#
#################################################################
#



#---------------------------------------------------------------
#
# info sonderreadings
#
# reading '.info' 			wenn definiert -> infotext für device
# reading '.change' 		wenn definiert -> angeforderte deviceänderung
# reading '.change_inf' 	wenn definiert -> info für angeforderte deviceänderung
# reading '.lock' 			sperrt das Interface (1 - alles / 2 alles bis auf trigger)
# reading 'Sys_Extension' 	'on' gibt Systemerweiterung frei
#
#---------------------------------------------------------------
#
# info conffile - austausch eines/mehrerer devices
# I Information zu Devicetausch
# Q dummy1#zu schaltendes geraet#device
# Q dummy2#zu schaltendes geraet2#device
#
#################################################################

# MSW_CHECKPOINT_PRE_TECH_20261220
# Accepted UI and assistant baseline before technical module changes.
# Restore the complete checkpoint module and matching DE/EN language files.
package main;
use Time::Local;
use strict;
use warnings;
use POSIX;
use SetExtensions;
use LWP::Simple;
use JSON;
use HttpUtils;
use Color; 


my @msw;
my $codelenght    = 100; # abbruch der ansicht ( schnellansicht ) nach x zeichen

our %FW_webArgs; # FHEMWEB arguments for the currently rendered detail page

# Schriftfarben der Befehlszweige nach ID (zentral aenderbar).
# ID 0 = keine ID: Standardfarbe des FHEMWEB-Styles beibehalten.
my %MSwitch_ID_Farben = (
    0  => 'inherit',
    1  => '#b91c1c', # Rot
    2  => '#1555b5', # Blau
    3  => '#16803c', # Gruen
    4  => '#800080', # Violett
    5  => '#c06000', # Orange
    6  => '#008080', # Tuerkis
    7  => '#a52a2a', # Braun
    8  => '#b00070', # Magenta
    9  => '#4b0082', # Indigo
    10 => '#606000', # Oliv
);

# Nicht explizit hinterlegte IDs bekommen eine automatisch berechnete Farbe.
sub MSwitch_ID_Farbe {
    my ($id) = @_;
    $id = 0 if !defined($id) || $id !~ /\A[0-9]+\z/;
    $id = 0 + $id;
    return $MSwitch_ID_Farben{$id} if exists $MSwitch_ID_Farben{$id};

    my $winkel = $id * 137.507764;
    my $farbton = $winkel - 360 * int($winkel / 360);
    return sprintf('hsl(%.3f, 70%%, 34%%)', $farbton);
}
my $anzahlmswitch = 0;
my $shutdowned    = 0;
my $foundcfgs     = 0;
my $err           = "";
my $updateinfo    = "";  # wird mit info zu neuen versionen besetzt
my $generalinfo   = "";  # wird mit aktuellen informationen besetzt
my $updateinfolink =
"https://raw.githubusercontent.com/Byte009/Fhem-MSwitch-Beta/master/updatenfo.txt";
my $templatefile =
  "https://raw.githubusercontent.com/Byte009/MSwitch_Templates/master/";
my $widgetfile   = "www/MSwitch/MSwitch_widgets.txt";
my $MSwitch_Language_Dir = "www/MSwitch";
my (%MSwitch_UI_TextCache, %MSwitch_UI_RowCache, %MSwitch_UI_HelpCache);
my %MSwitch_UI_WizardCache;
my @MSwitch_UI_Available;
my $MSwitch_UI_Default = 'EN';
my $MSwitch_UI_AttrSpec = 'MSwitch_Language';
my $conffile     = "www/MSwitch/MSwitch_Conf.txt";
 
my $backupfile= "restoreDir/MSwitch/";
my $restoredir   = "restoreDir/MSwitch/";
my $cmdprocessing = "block";  #cmd standart block oder lineverarbeitung
my $backupfilen= "restoreDir";
my $restoredirn= "restoreDir"; 

my $support      = "Support Mail: Byte009\@web.de";
my $autoupdate   = 'on';                                 # off/on
my $version      = '8.0.8';                               # version
my $wizard       = 'on';                                 # on/off   - not in use
my $importnotify = 'on';                                 # on/off   - not in use
my $importat     = 'on';                                 # on/off   - not in use
my $vupdate      = 'V6.3'
  ; # versionsnummer der datenstruktur . änderung der nummer löst MSwitch_VersionUpdate aus .
my $undotime      = 3000;    # Standarzeit in der ein Undo angeboten wird
my $startsafemode = 1;
my $savecount     = 60
  ; # anzahl der zugriff im zeitraum zur auslösung des safemodes. kann durch attribut überschrieben werden .
my $savemodetime   = 3;      # Zeit für Zugriffe im Safemode ( 100000 = 1 sec )
my $savemode2block = 60;
my $rename         = "off";  # on/off rename in der FW_summary möglich
my $showcom        = "off";
my $webwidget      = 0;      # standartverhalten webwidgets
my $standartstartdelay = 30
  ; # zeitraum nach fhemstart , in dem alle aktionen geblockt werden. kann durch attribut überschrieben werden .
my $deletesavedcmds = 1800
  ; # zeitraum nachdem gespeicherte devicecmds gelöscht werden ( beschleunigung des webinterfaces )
my $deletesavedcmdsstandart = "nosave"
  ; # standartverhalten des attributes "MSwitch_DeleteCMDs" <manually,nosave,automatic>

# standartlist ignorierter Devices . kann durch attribut überschrieben werden .
my @doignore =
  qw(notify allowed at watchdog doif fhem2fhem telnet FileLog readingsGroup FHEMWEB autocreate eventtypes readingsproxy SVG cul);
my $startmode               = "Notify";    # Startmodus des Devices nach Define
my $wizardreset             = 3600;        #Timeout für Wizzard
my $MSwitch_generate_Events = "1";
my $statistic;
my $debugging    = "0";
my $configdevice = "";
$data{MSwitch}{updateinfolink} = $updateinfolink;
$data{MSwitch}{version}        = $version;
$data{MSwitch}{Log}            = "all";

if ( 1 == 1 ) {
    my $param = {
        url     => $updateinfolink . "?msw_ts=" . int(gettimeofday() * 1000000),
        timeout => 5,
        hash    => ''
        ,    # Muss gesetzt werden, damit die Callback funktion wieder $hash hat
        method => "GET",    # Lesen von Inhalten
        header => "User-Agent: None\r\nAccept: application/json"
        ,                   # Den Header gemäß abzufragender Daten ändern
        callback =>
          \&X_ParseHttpResponse # Diese Funktion soll das Ergebnis dieser HTTP Anfrage bearbeiten
    };

#HttpUtils_NonblockingGet($param);  	# Starten der HTTP Abfrage. Es gibt keinen Return-Code.
    ( $err, $updateinfo ) = HttpUtils_BlockingGet($param);
    if (
        length($err) >
        1 )    # wenn ein Fehler bei der HTTP Abfrage aufgetreten ist
    {
        Log3( "MSwitch", 5, "$err" );
    }
}

my @uinfos = split(/\r?\n/, $updateinfo // "");
$data{MSwitch}{Version}            = $uinfos[1];
$data{MSwitch}{Updateinformation}  = $uinfos[2];
$data{MSwitch}{Generalinformation} = $uinfos[3];

my $startmessage = "";
$startmessage .=
  "     -> Version $version... loading files and system variables\n";

if ( !$err && defined $uinfos[1] && $uinfos[1] =~ /\A[0-9]+(?:\.[0-9]+)*\z/ ) {
    my @remote = split /\./, $uinfos[1];
    my @local  = split /\./, $version;
    my $cmp = 0;
    for (my $i = 0; $i < @remote || $i < @local; $i++) {
        $cmp = ($remote[$i] // 0) <=> ($local[$i] // 0);
        last if $cmp;
    }
    $startmessage .= $cmp > 0
        ? "     -> System: Beta update available: $uinfos[1]\n"
        : "     -> System: no Beta update available\n";
} else {
    $startmessage .= "     -> System: Beta version unavailable\n";
}

$startmessage .= "     -> setting undotime... " . $undotime . "sec\n";
$startmessage .= "     -> setting rename... $rename\n";
$startmessage .=
    "     -> setting wizard... "
  . $wizard
  . ", resettime: "
  . $wizardreset . "sec\n";
$startmessage .=
  "     -> setting startdelay... " . $standartstartdelay . "sec\n";
$startmessage .= "     -> setting startmode... $startmode\n";

## lade widgets
delete $data{MSwitch}{Widget};

# lade widgets
my $widgetname;
my $verteiler = "";
my $pfad      = "";
if ( open( HELP, "<./$widgetfile" ) ) {
    while (<HELP>) {
        next if $_ eq "\n";

        if ( $_ eq "[MSwitchwidgetName]\n" )   { $pfad = "Name";    next; }
        if ( $_ eq "[MSwitchwidgetHtml]\n" )   { $pfad = "Html";    next; }
        if ( $_ eq "[MSwitchidgetScript]\n" )  { $pfad = "Script";  next; }
        if ( $_ eq "[MSwitchidgetReading]\n" ) { $pfad = "Reading"; next; }
        if ( $_ eq "[MSwitchwidgetEND]\n" )    { $pfad = "";        next; }
        if ( $_ eq "[MSwitchidgetCode]\n" )    { $pfad = "Code";    next; }
        if ( $_ eq "[MSwitchSystem]\n" )       { $pfad = "System";  next; }
        if ( $pfad eq "Name" ) {
            $_ =~ s/\n//g;
            $widgetname = $_;
            $data{MSwitch}{Widget}{$_}{name} = $widgetname;
        }
        if ( $pfad eq "Html" ) {
            $data{MSwitch}{Widget}{$widgetname}{html} .= $_;
        }
        if ( $pfad eq "Script" ) {
            $data{MSwitch}{Widget}{$widgetname}{script} .= $_;
        }
        if ( $pfad eq "Reading" ) {
            $_ =~ s/\n//g;
            $data{MSwitch}{Widget}{$widgetname}{reading} .= $_;
        }
        if ( $pfad eq "Code" ) {
            $_ =~ s/\n//g;
            $data{MSwitch}{Widget}{$widgetname}{code} .= $_;
        }
        if ( $pfad eq "System" ) {
            $_ =~ s/\n//g;
            $data{MSwitch}{Widget}{$widgetname}{system} .= $_;
        }
    }
    close(HELP);
    $startmessage .= "     -> widgetfile ($widgetfile) loaded - Widgets on\n";
    $startmessage .= "     -> verfuegbare Widgets: ";
    my $inhalt1 = $data{MSwitch}{Widget};
    for my $a ( sort keys %$inhalt1 ) {
        $startmessage .= "[$a],";
    }
    chop($startmessage);
    $startmessage .= "\n";
}
else {
    $startmessage .=
      "!!!  -> no widgetfile ($widgetfile) found - Widgets off\n";
}

# einmal beim Laden/Reload des Moduls lesen. Keine separaten Hilfedateien.
$startmessage .= MSwitch_UI_LoadLanguages($MSwitch_Language_Dir);

$startmessage .= "     -> autoupdate devices status: $autoupdate \n";
$startmessage .= "     -> $support\n";
$startmessage .= "     -> Mswitch initializing ready\n";
Log3( "MSwitch", 5,
    "Messages collected while initializing MSwitch-System:\n$startmessage" );
$data{MSwitch}{startmessage} = $startmessage;
$startmessage = "";
sub MSwitch_Checkcond_time($$);
sub MSwitch_Checkcond_state($$);
sub MSwitch_Checkcond_day($$$$);
sub MSwitch_Createtimer($);
sub MSwitch_Execute_Timer($);
sub MSwitch_LoadHelper($);
sub MSwitch_debug2($$);
sub MSwitch_ChangeCode($$);
sub MSwitch_Add_Device($$);
sub MSwitch_Del_Device($$);
sub MSwitch_Debug($);
sub MSwitch_Exec_Notif($$$$$);
sub MSwitch_checkcondition($$$);
sub MSwitch_Delete_Delay($$);
sub MSwitch_Check_Event($$);
sub MSwitch_makeAffected($);
sub MSwitch_backup($);
sub MSwitch_backup_this($$);
sub MSwitch_backup_all($);
sub MSwitch_restore_all($);
sub MSwitch_restore_this($$);
sub MSwitch_backup_done($);
sub MSwitch_checktrigger(@);
sub MSwitch_Cmd(@);
sub MSwitch_toggle($$);
sub MSwitch_Getconfig($$);
sub MSwitch_saveconf($$);
sub MSwitch_replace_delay($$);
sub MSwitch_repeat($);
sub MSwitch_Createrandom($$$);
sub MSwitch_Execute_randomtimer($);
sub MSwitch_Clear_timer($);
sub MSwitch_Createnumber($);
sub MSwitch_Createnumber1($);
sub MSwitch_Savemode($);
sub MSwitch_set_dev($);
sub MSwitch_EventBulk($$$$);
sub MSwitch_priority(@);
sub MSwitch_sort(@);
sub MSwitch_dec($$);
sub MSwitch_makefreecmd($$);
sub MSwitch_makefreecmdonly($$);
sub MSwitch_clearlog($);
sub MSwitch_LOG($$$);
sub MSwitch_Getsupport($);
sub MSwitch_setconfig($$);
sub MSwitch_check_setmagic_i($$);
sub MSwitch_Eventlog($$);
sub MSwitch_Writesequenz($);
sub MSwitch_del_singlelog($$);
sub MSwitch_Checkcond_history($$);
sub MSwitch_fhemwebconf($$$$);
sub MSwitch_setbridge($$);
sub MSwitch_makegroupcmd($$);
sub MSwitch_makegroupcmdout($$);
sub MSwitch_gettemplate($$);
sub MSwitch_Delete_specific_Delay($$$);
sub MSwitch_whitelist($$);
sub MSwitch_PerformHttpRequest($$);
sub MSwitch_savetemplate($$$);
sub MSwitch_CreateStatusReset(@);
sub MSwitch_Get_Backup_inhalt(@);
sub MSwitch_Asc($);

##############################

my $attrdummy =
    "  disable:0,1"
  . "  MSwitch_CMD_processing:block,line"
  . "  $MSwitch_UI_AttrSpec"
  . "  MSwitch_Format_Lastdelay"
  . "  MSwitch_Delay_Count:0,1,5,10,30,60"
  . "  MSwitch_INIT:save,cfg"
  . "  MSwitch_Debug:0,1"
  . "  MSwitch_State_Counter:off,24_Hours,manuell,after_switch"
  . "  MSwitch_use_WebWidgets:0,1"
  . "  MSwitch_Expert:0,1"
  . "  MSwitch_Help:0,1"
  . "  disabledForIntervals"
  . "  MSwitch_Safemode:0,1,2"
  . "  MSwitch_Readings:textField-long"
  . "  MSwitch_Mode:Full,Notify,Toggle,Dummy"
  . "  MSwitch_Selftrigger_always:0,1,2"
  . "  MSwitch_Statistic:0,1"
  . "  MSwitch_generate_Events:0,1"
  . "  MSwitch_generate_Events_selected:textField-long"
  . "  useSetExtensions:0,1"
  . "  setList:textField-long "
  . "  MSwitch_Comment_to_Room:0,1"
  . "  readingList:textField-long "
  . "  MSwitch_SysExtension:0,1,2 "
  . "  MSwitch_lastState:textField-long"
  . "  useSetExtensions:0,1";

my $attractivedummy =
    "  disable:0,1"
  . "  MSwitch_CMD_processing:block,line"
  . "  MSwitch_Format_Lastdelay"
  . "  MSwitch_Delay_Count:0,1,5,10,30,60"
  . "  $MSwitch_UI_AttrSpec"
  . "  MSwitch_INIT:save,cfg"
  . "  MSwitch_State_Counter:off,24_Hours,manuell,after_switch"
  . "  MSwitch_Debug:0,1,2,3,4"
  . "  disabledForIntervals"
  . "  MSwitch_Expert:0,1"
  . "  MSwitch_Modul_Mode:0,1"
  . "  MSwitch_generate_Events:0,1"
  . "  MSwitch_generate_Events_selected:textField-long"
  . "  MSwitch_Readings:textField-long"
  . "  MSwitch_use_WebWidgets:0,1"
  . "  MSwitch_EventMap:textField-long"
  . "  stateFormat:textField-long"
  . "  MSwitch_Eventhistory:0,1,2,3,4,5,10,20,30,40,50,60,70,80,90,100,150,200"
  . "  MSwitch_Eventhistory_to_Reading:0,1"
  . "  MSwitch_Eventhistory_timestamp_to_Reading:0,1"
  . "  MSwitch_Eventhistory_realtime_to_Reading:0,1"
  . "  MSwitch_Delete_Delays:0,1,2,3"
  . "  MSwitch_Help:0,1"
  . "  MSwitch_Comment_to_Room:0,1"
  . "  MSwitch_Ignore_Types:textField-long "
  . "  MSwitch_Extensions:0,1"
  . "  MSwitch_Safemode:0,1,2"
  . "  MSwitch_Statistic:0,1"
  . "  MSwitch_DeleteCMDs:manually,automatic,nosave"
  . "  MSwitch_Mode:Full,Notify,Toggle,Dummy"
  . "  MSwitch_Selftrigger_always:0,1,2"
  . "  useSetExtensions:0,1"
  . "  MSwitch_Snippet:textField-long "
  . "  MSwitch_setList:textField-long "
  . "  setList:textField-long "
  . "  readingList:textField-long "
  . "  MSwitch_Device_Groups:textField-long"
  . "  MSwitch_ExtraktfromHTTP:textField-long"
  . "  MSwitch_ExtraktHTTPMapping:textField-long"
  . "  MSwitch_ExtraktHTTP_max"
  . "  MSwitch_Switching_once:0,1 "
  . "  MSwitch_SysExtension:0,1,2 "
  . "  MSwitch_lastState:textField-long"
  . "  useSetExtensions:0,1"
  . $readingFnAttributes;

my $attrresetlist =
    "  MSwitch_CMD_processing:block,line"
  . "  disable:0,1"
  . "  disabledForIntervals"
  . "  MSwitch_Format_Lastdelay"
  . "  MSwitch_Delay_Count:0,1,5,10,30,60"
  . "  MSwitch_use_WebWidgets:0,1"
  . "  MSwitch_State_Counter:off,24_Hours,manuell,after_switch"
  . "  $MSwitch_UI_AttrSpec"
  . "  MSwitch_INIT:save,cfg"
  . "  stateFormat:textField-long"
  . "  MSwitch_Comments:0,1"
  . "  MSwitch_Read_Log:0,1"
  . "  MSwitch_Statistic:0,1"
  . "  MSwitch_Hidecmds"
  . "  MSwitch_Help:0,1"
  . "  MSwitch_Readings:textField-long"
  . "  MSwitch_EventMap:textField-long"
  . "  MSwitch_Debug:0,1,2,3"
  . "  MSwitch_Expert:0,1"
  . "  MSwitch_Delete_Delays:0,1,2,3,4"
  . "  MSwitch_Include_Devicecmds:0,1"
  . "  MSwitch_Comment_to_Room:0,1"
  . "  MSwitch_generate_Events:0,1"
  . "  MSwitch_generate_Events_selected:textField-long"
  . "  MSwitch_Include_Webcmds:0,1"
  . "  MSwitch_Include_MSwitchcmds:0,1"
  . "  MSwitch_Activate_MSwitchcmds:0,1"
  . "  MSwitch_Ignore_Types:textField-long "
  . "  MSwitch_Reset_EVT_CMD1_COUNT"
  . "  MSwitch_Reset_EVT_CMD2_COUNT"
  . "  MSwitch_Extensions:0,1"
  . "  MSwitch_DeleteCMDs:manually,automatic,nosave"
  . "  MSwitch_Modul_Mode:0,1"
  . "  MSwitch_Mode:Full,Notify,Toggle,Dummy"
  . "  MSwitch_Condition_Time:0,1"
  . "  MSwitch_Selftrigger_always:0,1,2"
  . "  MSwitch_RandomTime"
  . "  MSwitch_RandomNumber"
  . "  MSwitch_Safemode:0,1,2"
  . "  MSwitch_Snippet:textField-long "
  . "  MSwitch_Startdelay:0,10,20,30,60,90,120"
  . "  MSwitch_Wait"
  . "  MSwitch_Event_Wait:textField-long"
  . "  MSwitch_Sequenz:textField-long "
  . "  MSwitch_Sequenz_time"
  . "  MSwitch_setList:textField-long "
  . "  setList:textField-long "
  . "  readingList:textField-long "
  . "  MSwitch_Device_Groups:textField-long"
  . "  MSwitch_Func_AVG:textField-long"
  . "  MSwitch_Func_TEND:textField-long"
  . "  MSwitch_Func_DIFF:textField-long"
  . "  MSwitch_ExtraktfromHTTP:textField-long"
  . "  MSwitch_ExtraktHTTPMapping:textField-long"
  . "  MSwitch_ExtraktHTTP_max"
  . "  MSwitch_Eventhistory:0,1,2,3,4,5,10,20,30,40,50,60,70,80,90,100,150,200"
  . "  MSwitch_Eventhistory_to_Reading:0,1"
  . "  MSwitch_Eventhistory_timestamp_to_Reading:0,1"
  . "  MSwitch_Eventhistory_realtime_to_Reading:0,1"
  . "  MSwitch_Switching_once:0,1"
  . "  MSwitch_SysExtension:0,1,2 "
  . "  MSwitch_lastState:textField-long"
  . "  useSetExtensions:0,1"
  . $readingFnAttributes;
 
#################
my %sets;
my %setsnotify = (
    "timer"                => "on,off",
    "writelog"             => "",
    "reset_Switching_once" => "",
    "loadHTTP"             => "",
    "reset_device"         => "noArg",
    "active"               => "noArg",
    "inactive"             => "noArg",
    "del_function_data"    => "noArg",
    "del_history_data"     => "noArg",
    "del_delays"           => "",
    "backup_MSwitch"       => "noArg",
    "fakeevent"            => "noArg",
    "exec_cmd_1"           => "",
    "exec_cmd_2"           => "",
    "wait"                 => "",
    "reload_timer"         => "noArg",
    "del_repeats"          => "noArg",
    "change_renamed"       => "",
    "reset_cmd_count"      => "",
	"reload_Assoziations"      => "noArg",
    "reset_status_counter" => "noArg"
);


my %setstoggle = (
    "timer"                => "on,off",
    "writelog"             => "",
    "reset_Switching_once" => "",
    "reset_device"         => "noArg",
    "active"               => "noArg",
    "inactive"             => "noArg",
    "del_function_data"    => "noArg",
    "del_delays"           => "",
    "backup_MSwitch"       => "noArg",
    "fakeevent"            => "noArg",
    "wait"                 => "",
    "reload_timer"         => "noArg",
    "del_repeats"          => "noArg",
    "change_renamed"       => "",
    "on"                   => "noArg",
    "off"                  => "noArg",
	"reload_Assoziations"      => "noArg",
    "reset_status_counter" => "noArg"
);

my %setsfull = (
    "timer"                => "on,off",
    "writelog"             => "",
    "reset_Switching_once" => "",
    "reset_device"         => "noArg",
    "active"               => "noArg",
    "inactive"             => "noArg",
    "del_function_data"    => "noArg",
    "del_delays"           => "",
    "backup_MSwitch"       => "noArg",
    "fakeevent"            => "noArg",
    "wait"                 => "",
    "reload_timer"         => "noArg",
    "del_repeats"          => "noArg",
    "change_renamed"       => "",
    "on"                   => "noArg",
    "off"                  => "noArg",
	"toggle"               => "noArg",
    "reset_status_counter" => "noArg",
    "loadHTTP"             => "",
    "del_history_data"     => "noArg",
    "exec_cmd_1"           => "",
    "exec_cmd_2"           => "",
	"reload_Assoziations"      => "noArg",
    "reset_cmd_count"      => ""
);

my %setsdummywithst = (
    "timer"                => "on,off",
    "writelog"             => "",
    "reset_Switching_once" => "",
    "reset_device"         => "noArg",
    "del_delays"           => "",
    "backup_MSwitch"       => "noArg",
    "wait"                 => "",
    "del_repeats"          => "noArg",
    "reset_status_counter" => "noArg",
    "loadHTTP"             => "",
    "exec_cmd_1"           => "",
	"reload_Assoziations"      => "noArg",
    "exec_cmd_2"           => ""
);

my %setsdummywithoutst = (
    "reset_device"         => "noArg",
    "backup_MSwitch"       => "noArg",
    "reset_status_counter" => "noArg",
	"reload_Assoziations"      => "",
	"wait"                 => "",
);

my %gets = (
    "active_timer"         => "noArg",
    "restore_MSwitch_Data" => "noArg",
    "Eventlog"             => "sequenzformated,timeline,clear",
    "deletesinglelog"      => "noArg",
	"reload_Assoziations"      => "noArg",
    "config"               => "noArg"
);


####################

# Retired UI attributes: only for migration of existing devices and old backups.
# Do not reintroduce these names into any attribute catalog or runtime decision.
sub MSwitch_UI_RetiredAttr {
    my ($key) = @_;
    return defined($key) && ($key eq 'MSwitch_Style' || $key eq 'MSwitch_Futurelevel');
}

sub MSwitch_UI_RemoveRetiredAttrs {
    my ($device) = @_;
    return unless defined($device) && exists($defs{$device}) && ($defs{$device}{TYPE} // '') eq 'MSwitch';
    for my $key (qw(MSwitch_Style MSwitch_Futurelevel)) {
        delete $attr{$device}{$key} if exists($attr{$device});
    }
    # Config service had its own legacy preset readings and set/reading lists.
    # Do not touch ordinary devices' readings or their user-defined Set commands.
    if (ReadingsVal($device, '.msconfig', '0') eq '1') {
        delete $defs{$device}{READINGS}{MSwitch_Style};
        delete $defs{$device}{READINGS}{MSwitch_Futurelevel};
        for my $list (qw(setList readingList)) {
            next unless exists($attr{$device}{$list});
            $attr{$device}{$list} =~ s/(?<!\S)(?:MSwitch_Style|MSwitch_Futurelevel)(?::\S*)?(?:[ \t]+|$)//g;
        }
    }
    return;
}

sub MSwitch_Initialize($) {
    my ($hash) = @_;
    $hash->{SetFn}                   = "MSwitch_Set";
    $hash->{AsyncOutputFn}           = "MSwitch_AsyncOutput";
    $hash->{RenameFn}                = "MSwitch_Rename";
    $hash->{CopyFn}                  = "MSwitch_Copy";
    $hash->{GetFn}                   = "MSwitch_Get";
    $hash->{DefFn}                   = "MSwitch_Define";
    $hash->{UndefFn}                 = "MSwitch_Undef";
    $hash->{DeleteFn}                = "MSwitch_Delete";
    $hash->{ParseFn}                 = "MSwitch_Parse";
    $hash->{AttrFn}                  = "MSwitch_Attr";
    $hash->{NotifyFn}                = "MSwitch_Notify";
    $hash->{FW_detailFn}             = "MSwitch_fhemwebFn";
    $hash->{ShutdownFn}              = "MSwitch_Shutdown";
    $hash->{FW_deviceOverview}       = 1;
    $hash->{FW_addDetailToSummary}   = 1;
    $hash->{FW_summaryFn}            = "MSwitch_summary";
    $hash->{NotifyOrderPrefix}       = "50-";
    $hash->{DelayedShutdownFn}       = "MSwitch_delayed_Shutdown";
    $hash->{AttrList}                = $attrresetlist;
    # Bei reload koennen bereits vorhandene Devices noch eigene alte Attributlisten haben.
    # Nur veraltete UI-Attribute entfernen und die modusspezifische Liste aktualisieren.
    if ($init_done) {
        for my $device (keys %defs) {
            next if ($defs{$device}{TYPE} // '') ne 'MSwitch';
            delete $defs{$device}{MSwitch_Experimental_mode};
            delete $defs{$device}{MSwitch_Undo_mode};
            my $available = getAllAttr($device) // '';
            MSwitch_UI_RemoveRetiredAttrs($device);
            next if $available !~ /(?:^|\s)(?:MSwitch_Style|MSwitch_Futurelevel)(?::[^\s]+)?(?:\s|$)/
                && $available =~ /(?:^|\s)\Q$MSwitch_UI_AttrSpec\E(?:\s|$)/;
            my $list = $attrresetlist;
            if (AttrVal($device, 'MSwitch_Mode', $startmode) eq 'Dummy') {
                $list = AttrVal($device, 'MSwitch_Selftrigger_always', 0) > 0
                    ? $attractivedummy : $attrdummy;
            }
            setDevAttrList($device, $list);
        }
    }
    $hash->{helper}{countdownstatus} = "inactive";
    # Also handle reload without a complete FHEM restart.
    if ($init_done) {
        InternalTimer(gettimeofday() + 1, "MSwitch_RefreshConfig", "reload", 0);
    }
}
####################

sub MSwitch_defineWidgets($) {
    my ($hash) = @_;
    my $name = $hash->{NAME};
    delete $data{MSwitch}{$name}{activeWidgets};
    if ( AttrVal( $name, 'MSwitch_SysExtension', "0" ) eq "0" ) {
        return;
    }
   
   
  # my $testcode = ReadingsVal( $name, '.sysconf', 'undef' );
  
  
  my $val = ReadingsVal( $name, '.sysconf', '' );
  
  my $testcode = MSwitch_Asc($val);

  if ( $testcode eq "undef" ) {
        return;
    }
    $testcode =~ s/#\[dp\]/:/g;
    for my $a ( keys %{ $data{MSwitch}{Widget} } ) {
        $data{MSwitch}{$name}{activeWidgets}{$a} = "on";
    }
    return;
}

#####################
sub MSwitch_Rename($) {

    my ( $new_name, $old_name ) = @_;
    my $hash_new = $defs{$new_name};
    my $hashold  = $defs{$new_name}{$old_name};
    RemoveInternalTimer($hashold);
    MSwitch_DeleteRepeats($hashold);
    RemoveInternalTimer($hash_new);
    MSwitch_DeleteRepeats($hash_new);
    delete $modules{MSwitch}{defptr}{$old_name};
    $modules{MSwitch}{defptr}{$new_name} = $hash_new;
    return;
}

#####################################
sub MSwitch_delayed_Shutdown($) {
    my ($hash) = @_;
    my $Name = $hash->{NAME};
    my $timecond;
    my $typ = ReadingsVal( $Name, '.msconfig', '0' );
    if ( $typ eq "0" ) {
        return;
    }
    if ( $typ eq "1" ) {
        $timecond = gettimeofday() + 3;
        InternalTimer( $timecond, "MSwitch_FullBackup_save", $hash );
        return 10;
    }
    return;
}

#####################################

sub MSwitch_Shutdown_HEX($) {
    my ($hash) = @_;
    my $Name = $hash->{NAME};
    my $hex = MSwitch_backup_this( $hash, 'cleanup' );
    $hash->{DEF} = 'HEX ' . $hex;
    MSwitch_LOG( $Name, 1, "final Cleanup for $Name" );
    if ( AttrVal( 'global', 'autosave', '1' ) eq "1" ) {
        delete $hash->{READINGS};
    }
    else {
        $hash->{MSwitch_Init} = 'fhem.save';
        MSwitch_LOG( $Name, 1, "Autosave off, device $Name hold Data to fhem.save" );
    }
    return;
}

#####################################
sub MSwitch_Shutdown_end($) {
    my ($hash) = @_;
    my $Name = $hash->{NAME};
    CancelDelayedShutdown($Name);
    return;
}

#####################################
# Only accept a newer Beta service template for this module and data format.
sub MSwitch_ServiceRevision {
    my ($hex) = @_;
    return 0 unless defined $hex && length($hex) <= 2097152 && $hex =~ /\A[0-9a-fA-F]+\z/ && length($hex)%2 == 0;
    my $src = pack('H*',$hex);
    return 0 unless $src =~ /^#N -> MSwitch_Config\r?$/m
        && $src =~ /^#S \.V_Check -> \Q$vupdate\E\r?$/m
        && $src =~ /^#S \.msconfig -> 1\r?$/m
        && $src =~ /^#S \.Device_Affected_Details_new -> .+/m
        && $src =~ /^#S \.Device_Affected -> .+/m
        && $src =~ /^#A MSwitch_Modul_Mode -> 1\r?$/m
        && $src =~ /^#A setList -> .+/m && $src =~ /^#A readingList -> .+/m
        && $src =~ /^#A MSwitch_INIT -> cfg\r?$/m
        && $src =~ /^#S \.sysconf -> .*?data-msw-service="Beta" data-msw-revision="([0-9]{10})" data-msw-module="\Q$version\E".*<\/script>/m;
    return $1;
}

sub MSwitch_ServiceLocal {
    my $path = AttrVal('global','modpath','.')."/$conffile";
    return if -l $path || !-f $path;
    open(my $fh,'<:raw',$path) or return;
    my $hex = do { local $/; <$fh> };
    close $fh;
    return unless defined $hex;
    $hex =~ s/\s+\z//;
    return ($path,$hex,MSwitch_ServiceRevision($hex));
}

sub MSwitch_CheckService {
    my ($ch) = @_;
    return unless $ch && ($ch->{NAME}//'') eq 'MSwitch_Config' && ReadingsVal('MSwitch_Config','.msconfig',0) eq '1';
    my $seq = ++$ch->{helper}{mswServiceSeq};
    delete $ch->{helper}{mswServiceOffer};
    readingsSingleUpdate($ch,'MSwitch_ConfigOffer','-',1);
    my ($path,$local,$rev) = MSwitch_ServiceLocal();
    return unless $rev;
    my $ui = MSwitch_Asc(ReadingsVal('MSwitch_Config','.sysconf',''));
    my ($active) = $ui =~ /data-msw-service="Beta" data-msw-revision="([0-9]{10})"/;
    return unless $active;
    if ($rev > $active) {
        $ch->{helper}{mswServiceOffer} = [$rev,$local,$local];
        readingsSingleUpdate($ch,'MSwitch_ConfigOffer',$rev,1);
        return;
    }
    HttpUtils_NonblockingGet({
        url => 'https://raw.githubusercontent.com/Byte009/Fhem-MSwitch-Beta/master/www/MSwitch/MSwitch_Conf.txt?msw_ts='.int(gettimeofday()*1000000),
        timeout => 15, method => 'GET', ignoreredirects => 1,
        sslargs => {SSL_verify_mode=>1,SSL_verifycn_scheme=>'http',SSL_verifycn_name=>'raw.githubusercontent.com',SSL_hostname=>'raw.githubusercontent.com'},
        callback => sub {
            my ($p,$err,$body) = @_;
            return unless $defs{MSwitch_Config} && $defs{MSwitch_Config} == $ch && $seq == ($ch->{helper}{mswServiceSeq}//0);
            return if $err || ($p->{code}//0) != 200 || !defined $body;
            $body =~ s/\s+\z//;
            my $next = MSwitch_ServiceRevision($body);
            return unless $next > $rev && $next > $active && lc($body) ne lc($local);
            $ch->{helper}{mswServiceOffer} = [$next,$local,$body];
            readingsSingleUpdate($ch,'MSwitch_ConfigOffer',$next,1);
        }
    });
    return;
}

sub MSwitch_InstallService {
    my ($ch,$requested) = @_;
    my $offer = $ch->{helper}{mswServiceOffer};
    my ($path,$local,$rev) = MSwitch_ServiceLocal();
    return 'Bitte erneut nach einer Vorlage suchen.' unless $offer && $rev && $requested eq $offer->[0]
        && $offer->[1] eq $local && MSwitch_ServiceRevision($offer->[2]) eq $requested && $requested >= $rev;
    my $error;
    if ($requested == $rev) {
        $error = MSwitch_RefreshConfig('manual');
    } else {
        require File::Temp;
        my ($tmp,$backup);
        my $ok = eval {
            my @st = stat($path);
            die 'Datei nicht verfuegbar' unless @st;
            my $fh = File::Temp->new(TEMPLATE=>$path.'.new.XXXXXX',UNLINK=>1);
            $tmp = $fh->filename;
            binmode $fh;
            print {$fh} $offer->[2] or die "Schreiben: $!";
            close $fh or die "Schliessen: $!";
            chmod($st[2] & 0777,$tmp) or die "Dateirechte: $!";
            $backup = $tmp.'.previous';
            link($path,$backup) or die "Sicherung: $!";
            my (undef,$current) = MSwitch_ServiceLocal();
            die 'Vorlage wurde zwischenzeitlich geaendert' unless defined $current && $current eq $local;
            rename($tmp,$path) or die "Vorlagentausch: $!";
            $tmp = undef;
            $error = MSwitch_RefreshConfig('manual');
            die $error if $error;
            1;
        };
        if (!$ok) {
            my $reason=$@;
            if (!defined $tmp && defined $backup && -f $backup) {
                if (rename($backup,$path)) { MSwitch_RefreshConfig('manual'); }
                else { Log3('MSwitch_Config',1,"Ruecksicherung fehlgeschlagen: $backup"); }
            } elsif (defined $backup && -f $backup) { unlink $backup; }
            Log3('MSwitch_Config',1,"Config-Service: $reason");
            return 'Vorlage konnte nicht aktualisiert werden. Bitte FHEM-Log pruefen.';
        }
        unlink $backup;
    }
    return $error if $error;
    delete $ch->{helper}{mswServiceOffer};
    readingsSingleUpdate($ch,'MSwitch_ConfigOffer','-',1);
    return;
}


# Refresh the service after FHEM has restored both configuration and readings.
sub MSwitch_RefreshConfig($) {
    my ($phase) = @_;
    my $name = 'MSwitch_Config';
    my $ch = $defs{$name};
    return unless $ch && ($ch->{TYPE} // '') eq 'MSwitch'
        && ReadingsVal($name,'.msconfig',0) eq '1';
    return if $ch->{helper}{mswRefreshBusy};
    local $ch->{helper}{mswRefreshBusy} = 1;
    my $branch = 'Beta';
    my $label = "$branch $version";
    my $root = AttrVal('global','modpath','.');
    my $path = "$root/$conffile";
    my $changed = 0;
    my $ok = eval {
        require Time::HiRes;
        my $identity = sub {
            my @parts = ($branch,$version);
            for my $file ("$root/FHEM/98_MSwitch.pm", $path) {
                my @st = Time::HiRes::stat($file);
                die "Datei fehlt: $file" unless @st && $st[7];
                push @parts, @st[0,1,7,9,10];
            }
            return join('-',@parts);
        };
        my $stamp = $identity->();
        open(my $fh,'<:raw',$path) or die "Vorlage nicht lesbar: $!";
        my $hex = do { local $/; <$fh> };
        close $fh;
        die "Ungueltige HEX-Vorlage" unless defined $hex && $hex =~ /\A[0-9a-fA-F]+\s*\z/;
        $hex =~ s/\s+\z//;
        die "Unvollstaendige HEX-Vorlage" if length($hex) % 2;
        my $src = MSwitch_Asc($hex);
        my (%r,%a);
        for my $line (split /\r?\n/, $src) {
            next unless $line =~ /^#([SA]) (\S+) -> (.*)$/;
            my ($kind,$key,$val) = ($1,$2,$3);
            $val =~ s/#\[nl\]/\n/g;
            if ($kind eq 'S') { $r{$key} = $val; }
            else { $a{$key} = $val; }
        }
        die "Falsche oder unvollstaendige Config-Vorlage" unless
            $src =~ /^#N -> MSwitch_Config\r?$/m && ($r{'.msconfig'} // '') eq '1'
            && ($r{'.V_Check'} // '') eq $vupdate
            && ($r{'.sysconf'} // '') =~ m{</script>}i
            && index($r{'.sysconf'},qq{data-msw-service="$branch"}) >= 0
            && $r{'.Device_Affected'} && $r{'.Device_Affected_Details_new'}
            && ($a{MSwitch_Modul_Mode} // '') eq '1' && $a{setList} && $a{readingList}
            && ($a{MSwitch_INIT} // '') eq 'cfg' && $stamp eq $identity->();
        for my $key (qw(.sysconf .Device_Affected_Details_new .Trigger_condition)) {
            $r{$key} = MSwitch_Hex($r{$key}) if exists $r{$key};
        }
        my @attrs = qw(setList readingList MSwitch_setList devStateIcon MSwitch_SysExtension MSwitch_Modul_Mode);
        my @owned = grep { /\A(?:\.V_Check|\.sysconf|\.Trigger_condition|\.Device_Affected(?:_Details_new)?|\.Distributor|\.Trigger_time_[1-5]|\.Device_Events|\.Trigger_(?:on|off|device|cmd_on|cmd_off))\z/ } keys %r;
        my $matches = sub {
            for my $key (@attrs) {
                return 0 if exists($attr{$name}{$key}) != exists($a{$key});
                return 0 if exists $a{$key} && $attr{$name}{$key} ne $a{$key};
            }
            for my $key (@owned) {
                return 0 if ReadingsVal($name,$key,'') ne $r{$key};
            }
            return 1;
        };
        if ($phase eq 'manual' || $stamp ne ReadingsVal($name,'.mswConfigStamp','')
            || !$matches->() || ReadingsVal($name,'MSwitch_ConfigUpdate','') !~ /^Aktualisiert /) {
            $changed = 1;
            for my $key (@attrs) {
                if (exists $a{$key}) { $attr{$name}{$key} = $a{$key}; }
                else { delete $attr{$name}{$key}; }
            }
            my %owned = map { $_ => 1 } @owned;
            for my $key (keys %r) {
                next if !$owned{$key} && exists $ch->{READINGS}{$key};
                readingsSingleUpdate($ch,$key,$r{$key},0);
            }
            readingsSingleUpdate($ch,'MSwitch_instVerion',$version,0);
            delete @{$data{MSwitch}{$name}}{qw(Device_Affected_Details TCond setlist)};
            MSwitch_defineWidgets($ch);
            delete $ch->{helper}{eventtoid};
            for my $line (split /\n/, $r{'.Distributor'} // '') {
                my ($key,$val) = split /=>/, $line, 2;
                $ch->{helper}{eventtoid}{$key} = $val if defined $val;
            }
            MSwitch_set_dev($ch);
            MSwitch_Createtimer($ch);
            die "Pruefung nach Import fehlgeschlagen" unless $matches->() && $stamp eq $identity->();
            readingsSingleUpdate($ch,'.mswConfigStamp',$stamp,0);
            readingsSingleUpdate($ch,'MSwitch_ConfigUpdate',"Aktualisiert - $label - ".TimeNow(),1);
        }
        1;
    };
    if (!$ok) {
        my $reason = $@ || 'Unbekannter Fehler';
        Log3($name,1,"$name: Config-Import fehlgeschlagen: $reason");
        my $msg = "Fehler - $label - ".TimeNow()." - siehe FHEM-Log";
        readingsSingleUpdate($ch,'MSwitch_ConfigUpdate',$msg,1);
        return $msg;
    }
    Log3($name,3,"$name: Config-Service aktualisiert ($label, $phase)") if $changed;
    return;
}


sub MSwitch_Shutdown($) {
    my ($hash) = @_;
    my $Name = $hash->{NAME};



    if ( $anzahlmswitch == 0 ) {
        @msw           = devspec2array("TYPE=MSwitch");
        $anzahlmswitch = @msw;
    }
    $shutdowned++;

    my $showevents = AttrVal( $Name, "MSwitch_generate_Events", 0 );
    if ( AttrVal( $Name, 'MSwitch_Debug', '0' ) ne "0" ) { $showevents = 1 }

    # speichern gesetzter delays
    my $delays = $hash->{helper}{delays};
    my $x      = 1;
    my $seq;
    for my $seq ( keys %$delays ) {
		
		my $showevents = MSwitch_checkselectedevent( $hash, "SaveDelay_$x" );
        readingsSingleUpdate( $hash, "SaveDelay_$x", $seq, $showevents );
        $x++;
    }
    delete $data{MSwitch}{devicecmds1};
    delete $data{MSwitch}{last_devicecmd_save};

    if ( $hash->{MSwitch_Init} eq 'fhem.cfg' ) {
        MSwitch_Shutdown_HEX($hash);
        $foundcfgs++;
    }

    if ( $shutdowned == $anzahlmswitch && $foundcfgs > 0 ) {
        if ( AttrVal( 'global', 'autosave', '1' ) eq "1" ) {
            fhem("save");
        }
    }
    return "wait";
}
#####################################
sub MSwitch_Copy ($) {
    my ( $old_name, $new_name ) = @_;
    my $hash        = $defs{$new_name};
    my $oldhash     = $defs{$old_name};
    my $testreading = $oldhash->{READINGS};
    my @areadings   = keys %$testreading;
    my $cs          = "attr $new_name disable 1";
    my $errors      = AnalyzeCommandChain( undef, $cs );
    if ( defined($errors) ) {
         MSwitch_LOG( $new_name, 0, "ERROR $cs" );
    }
    for my $key (@areadings) {
        my $tmp = ReadingsVal( $old_name, $key, 'undef' );
		MSwitch_LOG( $new_name, 3, "Copy-cmd setreading " . $new_name . " " . $key . " " . $tmp );
        fhem( "setreading " . $new_name . " " . $key . " " . $tmp );
    }
    MSwitch_LoadHelper($hash);
    return;
}

#####################
sub MSwitch_summary_info($) {
    my ($hash) = @_;
    my $Name   = $hash->{NAME};
    my $ret    = "<br>test $FW_room";
    return $ret;
}

####################
sub MSwitch_summary($) {
    my ( $wname, $name, $room, $test1 ) = @_;
    my $hash     = $defs{$name};
    my $testroom = "undef";
    if ( $configdevice ne "" && $configdevice ne "undef" ) {
        $testroom = ReadingsVal( $configdevice, 'MSwitch_inforoom', 'undef' );
    }
    else {
        my @found_devices = devspec2array("TYPE=MSwitch:FILTER=.msconfig=1");
        if ( @found_devices > 0 ) {
            $testroom =
              ReadingsVal( $found_devices[0], 'MSwitch_inforoom', 'undef' );
        }
        else {
            $configdevice = "undef";
        }
    }

    my $mode = AttrVal( $name, 'MSwitch_Mode', 'Notify' );
    if ( exists $hash->{helper}{mode} && $hash->{helper}{mode} eq "absorb" ) {
        return "Device ist im Konfigurationsmodus.";
    }

    my @areadings = keys %$test1;
    if ( !grep /group/, @areadings ) {
        $data{MSwitch}{$name}{Ansicht} = "detail";
        return;
    }

    $data{MSwitch}{$name}{Ansicht} = "room";
    return if $testroom ne $room;
    my $info = AttrVal( $name, 'comment', 'No Info saved at ATTR omment' );
    my $image    = ReadingsVal( $name, 'state', 'undef' );
    my $ret      = '';
    my $devtitle = '';
    my $option   = '';
    my $html     = '';
    my $triggerc = 1;
    my $timer    = 1;
    my $trigger  = ReadingsVal( $name, '.Trigger_device', 'undef' );
    my @devaff   = split( / /, MSwitch_makeAffected($hash) );
    $option .= "<option value=\"affected devices\">affected devices</option>";

    for (@devaff) {
        $devtitle .= $_ . ", ";
        $option   .= "<option value=\"$_\">" . $_ . "</option>";
    }
    chop($devtitle);
    chop($devtitle);
    my $affected =
        "<select style='width: 12em;' title=\""
      . $devtitle . "\" >"
      . $option
      . "</select>";

    # time
    my $optiontime;
    my $devtitletime = '';
    my $triggertime  = ReadingsVal( $name, '.Trigger_device', 'not defined' );
    my $devtime1     = ReadingsVal( $name, '.Trigger_time_1', '' );
    my $devtime2     = ReadingsVal( $name, '.Trigger_time_2', '' );
    my $devtime3     = ReadingsVal( $name, '.Trigger_time_3', '' );
    my $devtime4     = ReadingsVal( $name, '.Trigger_time_4', '' );
    $optiontime .= "<option value=\"Time:\">At: aktiv</option>";

    if ( $mode ne "Notify" ) {
        $optiontime .= "<option value=\"$devtime1\">" . $devtime1 . "</option>"
          if $devtime1 ne 'undef' and $devtime1 ne "";
        $optiontime .= "<option value=\"$devtime2\">" . $devtime2 . "</option>"
          if $devtime2 ne 'undef' and $devtime2 ne "";
    }

    $optiontime .= "<option value=\"$devtime3\">" . $devtime3 . "</option>"
      if $devtime3 ne 'undef' and $devtime3 ne "";
    $optiontime .= "<option value=\"$devtime4\">" . $devtime4 . "</option>"
      if $devtime4 ne 'undef' and $devtime4 ne "";

    my $affectedtime = '';
    if (    $devtime4 eq ''
        and $devtime3 eq ''
        and $devtime2 eq ''
        and $devtime1 eq '' )
    {
        $timer = 0;
        $affectedtime =
            "<select style='width: 12em;' title=\""
          . $devtitletime
          . "\" disabled ><option value=\"Time:\">At: inaktiv</option></select>";
    }
    else {
        chop($devtitletime);
        chop($devtitletime);
        $affectedtime =
            "<select style='width: 12em;' title=\""
          . $devtitletime . "\" >"
          . $optiontime
          . "</select>";
    }

    if ( $info eq 'No Info saved at ATTR omment' ) {
        $ret .=
            "<input disabled title=\""
          . $info
          . "\" name='info' type='button'  value='Info' onclick =\"FW_okDialog('"
          . $info . "')\">";
    }
    else {
        $ret .=
            "<input title=\""
          . $info
          . "\" name='info' type='button'  value='Info' onclick =\"FW_okDialog('"
          . $info . "')\">";
    }

    $ret .= " <input disabled name='Text1' size='10' type='text' value='Mode: "
      . $mode . "'> ";

    if ( $trigger eq 'no_trigger' || $trigger eq 'undef' || $trigger eq '' ) {
        $triggerc = 0;
        if ( $triggerc != 0 || $timer != 0 ) {
            $ret .=
"<select style='width: 18em;' title=\"\" disabled ><option value=\"Trigger:\">Trigger: inaktiv</option></select>";
        }
        else {
            if ( $mode ne "Dummy" ) {
                $affectedtime = "";
                $ret .=
                  "&nbsp;&nbsp;Multiswitchmode (no trigger / no timer)&nbsp;";
            }
            else {
                $affectedtime = "";
                $affected     = "";
                $ret .= "&nbsp;&nbsp;Dummymode&nbsp;";
            }
        }
    }
    else {
        $ret .= "<select style='width: 18em;' title=\"\" >";
        $ret .= "<option value=\"Trigger:\">Trigger: " . $trigger . "</option>";
        $ret .=
            "<option value=\"Trigger:\">on+cmd1: "
          . ReadingsVal( $name, '.Trigger_on', 'not defined' )
          . "</option>";
        $ret .=
            "<option value=\"Trigger:\">off+cmd2: "
          . ReadingsVal( $name, '.Trigger_off', 'not defined' )
          . "</option>";
        $ret .=
            "<option value=\"Trigger:\">only cmd1: "
          . ReadingsVal( $name, '.Trigger_cmd_on', 'not defined' )
          . "</option>";
        $ret .=
            "<option value=\"Trigger:\">only cmd2: "
          . ReadingsVal( $name, '.Trigger_cmd_off', 'not defined' )
          . "</option>";
        $ret .= "</select>";
    }
    $ret .= $affectedtime;
    $ret .= $affected;

    if ( ReadingsVal( $name, '.V_Check', 'not defined' ) ne $vupdate ) {
        $ret .= "
		</td><td informId=\"" . $name . "tmp\">Versionskonflikt ! 
		</td><td informId=\"" . $name . "tmp\">
		<div class=\"dval\" informid=\"" . $name . "-state\"></div>
		</td><td informId=\"" . $name . "tmp\">
		<div informid=\"" . $name . "-state-ts\">(please help)</div>
		 ";
    }
    else {
        if ( AttrVal( $name, 'disable', "0" ) eq '1' ) {
            $ret .= "
		</td><td informId=\"" . $name . "tmp\">State: 
		</td><td informId=\"" . $name . "tmp\">
		<div class=\"dval\" informid=\"" . $name . "-state\"></div>
		</td><td informId=\"" . $name . "tmp\">
		<div informid=\"" . $name . "-state-ts\">disabled</div>";
        }
        else {
            $ret .= "
		</td><td informId=\"" . $name . "tmp\">
		State: </td><td informId=\"" . $name . "tmp\">
		<div class=\"dval\" informid=\""
              . $name
              . "-state\">"
              . ReadingsVal( $name, 'state', '' ) . "</div>
		</td><td informId=\"" . $name . "tmp\">";
            if ( $mode ne "Notify" ) {
                $ret .=
                    "<div informid=\""
                  . $name
                  . "-state-ts\">"
                  . ReadingsTimestamp( $name, 'state', '' )
                  . "</div>";
            }
            else {
                $ret .=
                    "<div informid=\""
                  . $name
                  . "-state-ts\">"
                  . ReadingsTimestamp( $name, 'state', '' )
                  . "</div>";
            }
        }
    }
    $ret .= "<script>
	 \$( \"td[informId|=\'" . $name . "\']\" ).attr(\"informId\", \'test\');
	 \$(document).ready(function(){
	 \$( \".col3\" ).text( \"\" );
	// \$( \".devType\" ).text( \"MSwitch Inforoom: Anzeige der Deviceinformationen, Änderungen sind nur in den Details möglich.\" );
	});
	 </script>";
    $ret =~ s/#dp /:/g;
    return $ret;
}
#################################
sub MSwitch_check_init($) {
    my ($hash) = @_;
    my $Name = $hash->{NAME};

    if ( exists $data{MSwitch}{runningbackup}
        && $data{MSwitch}{runningbackup} eq "ja" )
    {
        return;
    }

    my $oldtrigger = ReadingsVal( $Name, '.Trigger_device', 'undef' );
    MSwitch_LOG( $Name, 6,"->$Name OLDTRIGGER - $oldtrigger " . __LINE__ );	
    if ( $oldtrigger ne 'undef' ) {
        $hash->{NOTIFYDEV} = $oldtrigger;
        readingsSingleUpdate( $hash, ".Trigger_device", $oldtrigger, 0 );
    }

    MSwitch_LoadDistributor($hash, $Name);
    return;
}

####################
sub MSwitch_LoadHelper($) {
    my ($hash) = @_;
    my $Name = $hash->{NAME};

    if ( exists $data{MSwitch}{runningbackup}
        && $data{MSwitch}{runningbackup} eq "ja" )
    {
        return;
    }

    MSwitch_UI_RemoveRetiredAttrs($Name);

    my $oldtrigger = ReadingsVal( $Name, '.Trigger_device', 'undef' );
    my $devhash;
    my $cdev       = '';
    my $ctrigg     = '';

    if ( $hash->{MSwitch_Init} eq "def" ) {
        return;
    }

    if ( defined $hash->{DEF} ) 
	{
        $devhash = $hash->{DEF};
        my @dev = split( /#/, $devhash );
        $devhash = $dev[0];
        ( $cdev, $ctrigg ) = split( / /, $devhash );
        if ( defined $ctrigg ) {
            $ctrigg =~ s/\.//g;
        }
        else {
            $ctrigg = '';
        }
        if ( defined $devhash ) {
            $hash->{NOTIFYDEV} = $cdev; # stand auf global ... änderung auf ...
            if ( defined $cdev && $cdev ne '' ) {
                readingsSingleUpdate( $hash, ".Trigger_device", $cdev, 0 );
            }
        }
        else {
            $hash->{NOTIFYDEV} = 'no_trigger';
            readingsSingleUpdate( $hash, ".Trigger_device", 'no_trigger', 0 );
        }
    }


    if (   !defined $hash->{NOTIFYDEV}
        || $hash->{NOTIFYDEV} eq 'undef'
        || $hash->{NOTIFYDEV} eq '' )
    {
        $hash->{NOTIFYDEV} = 'no_trigger';
    }

    if ( $oldtrigger ne 'undef' ) {

        MSwitch_LOG( $Name, 6,"->$Name oldtrigger $oldtrigger  " . __LINE__ );	

        $hash->{NOTIFYDEV} = $oldtrigger;
        readingsSingleUpdate( $hash, ".Trigger_device", $oldtrigger, 0 );
    }
################
    MSwitch_set_dev($hash);
################
    if ( AttrVal( $Name, 'MSwitch_Activate_MSwitchcmds', "0" ) eq '1' ) {
        addToAttrList('MSwitchcmd');
    }

    if ( ReadingsVal( $Name, '.First_init', 'undef' ) ne 'done' ) {
        $hash->{helper}{config} = "no_config";
        readingsBeginUpdate($hash);
        readingsBulkUpdate( $hash, ".V_Check", $vupdate );
        if ( defined $ctrigg && $ctrigg ne '' ) {	
            readingsBulkUpdate( $hash, ".Device_Events", $ctrigg );
            $hash->{DEF} = $cdev;
        }
        else {
            readingsBulkUpdate( $hash, ".Device_Events", 'no_trigger' );
        }
        readingsBulkUpdate( $hash, ".Trigger_on",      'no_trigger' );
        readingsBulkUpdate( $hash, ".Trigger_off",     'no_trigger' );
        readingsBulkUpdate( $hash, ".Trigger_cmd_on",  'no_trigger' );
        readingsBulkUpdate( $hash, ".Trigger_cmd_off", 'no_trigger' );
        readingsBulkUpdate( $hash, ".Trigger_log",     'off' );
        readingsBulkUpdate( $hash, ".Device_Affected", 'no_device' );
        readingsBulkUpdate( $hash, ".Trigger_device",  'no_device' );
        readingsBulkUpdate( $hash, ".First_init",      'done' );
        readingsBulkUpdate( $hash, ".V_Check",         $vupdate );
        readingsEndUpdate( $hash, 0 );
        $hash->{NOTIFYDEV} = 'no_trigger';

        # setze ignoreliste
        my $initial_mode = MSwitch_ConfigAttr_ModeKey(AttrVal($Name,'MSwitch_Mode',$startmode),AttrVal($Name,'MSwitch_Selftrigger_always','0'));
        $attr{$Name}{MSwitch_Ignore_Types} //= join(" ", @doignore) if $initial_mode ne 'dummy';
        setDevAttrList($Name,$initial_mode eq 'dummy' ? $attrdummy : $initial_mode eq 'activeDummy' ? $attractivedummy : $attrresetlist);
    }

################ erste initialisierung eines devices

    if ( ReadingsVal( $Name, '.V_Check', 'undef' ) ne $vupdate
        && $autoupdate eq "on" )
    {
        MSwitch_VersionUpdate($hash);
    }
################

    if ( ReadingsVal( $Name, '.Trigger_on', 'undef' ) eq 'undef' ) {
        readingsBeginUpdate($hash);
        readingsBulkUpdate( $hash, ".Device_Events",   'no_trigger' );
        readingsBulkUpdate( $hash, ".Trigger_on",      'no_trigger' );
        readingsBulkUpdate( $hash, ".Trigger_off",     'no_trigger' );
        readingsBulkUpdate( $hash, ".Trigger_log",     'on' );
        readingsBulkUpdate( $hash, ".Device_Affected", 'no_device' );
        readingsEndUpdate( $hash, 0 );
    }

    MSwitch_defineWidgets($hash);    #Neustart aller genutzten widgets
    MSwitch_Createtimer($hash);      #Neustart aller timer

    #### savedelays einlesen
    my $counter = 1;
    while ( ReadingsVal( $Name, 'SaveDelay_' . $counter, 'undef' ) ne "undef" )
    {
        my $del = ReadingsVal( $Name, 'SaveDelay_' . $counter, 'undef' );
        my @msgarray = split( /#\[tr\]/, $del );
        my $timecond = $msgarray[4];
        if ( $timecond > time ) {
            $hash->{helper}{delays}{$del} = $timecond;
            InternalTimer( $timecond, "MSwitch_Restartcmd", $del );
        }
        $counter++;
    }
    fhem("deletereading $Name SaveDelay_.*");

    # eventtoid einlesen
    delete $hash->{helper}{eventtoid};
    MSwitch_LoadDistributor($hash, $Name);

    my $testnot = $hash->{NOTIFYDEV};
    if ( defined $testnot && length $testnot < 1 ) {
        $hash->{NOTIFYDEV} = 'no_trigger';
    }

    if ( ReadingsVal( $Name, '.Trigger_devic', 'undef' ) eq "all_events" ) {
        delete $hash->{NOTIFYDEV};
    }

    if ( AttrVal( $Name, 'MSwitch_Mode', "" ) eq 'Dummy' ) {
        $hash->{NOTIFYDEV} = 'no_trigger';
    }
	
	delete $hash->{MSwitch_Configdevice}; # Remove legacy status internal.
    delete $hash->{MSwitch_Experimental_mode};
    delete $hash->{MSwitch_Undo_mode};
    return;
}

####################

sub MSwitch_DefineHEX($$$) {

    my ( $hash, $arg, $name ) = @_;
    $data{MSwitch}{$name}{backupdatei} = $arg;
    MSwitch_restore_this( $hash, 'configfile' );
    #$hash->{DEF} = '# no_device';
    MSwitch_check_init($hash);
    readingsDelete( $hash, '.Trigger_log' );
	my $showevents = MSwitch_checkselectedevent( $hash, "waiting" );
    readingsSingleUpdate( $hash, "waiting", ( time + 10 ), $showevents );
    MSwitch_defineWidgets($hash);    #Neustart aller genutzten widgets
    MSwitch_Createtimer($hash);      #Neustart aller timer
    return;
}

####################

sub MSwitch_Define($$) {

    my ( $hash, $def ) = @_;
    my $loglevel   = 0;
    my @a          = split( "[ \t][ \t]*", $def );
    my $name       = $a[0];
    # Wait until fhem.cfg and fhem.save have been read.
    if ($name eq "MSwitch_Config") {
        InternalTimer(gettimeofday() + 1, "MSwitch_RefreshConfig", "startup", 0);
    }
    my $devpointer = $name;
    my $devhash    = '';
    my $template   = "no";
    my $defstring  = '';
    for (@a) {
        next if $_ eq $a[0];
        next if $_ eq $a[1];
        $defstring .= $_ . " ";
    }

    if ( $a[3] ) {
        $template = $a[3];
    }

    $modules{MSwitch}{defptr}{$devpointer} = $hash;
	$hash->{MSwitch_Modulversion}         = $version;
    $hash->{MSwitch_Datenstruktur} = $vupdate;
    $hash->{MSwitch_Autoupdate}    = $autoupdate;
    $hash->{MODEL}                         = $startmode . " " . $version;
    $hash->{MSwitch_Init}                          = 'fhem.save';
	
    if ( $defstring =~ m/HEX.*/ ) {
        $hash->{MSwitch_Init} = 'fhem.cfg';
        MSwitch_DefineHEX( $hash, $template, $name );
        $attr{$name}{MSwitch_INIT} = 'cfg';
        return;
    }

    if ( $defstring =~ m/wizard.*/ ) {
        $hash->{helper}{mode}      = 'absorb';
        $hash->{helper}{modesince} = time;
        $hash->{helper}{template}  = $template;
    }

    if ( $init_done && !defined( $hash->{OLDDEF} ) ) {
        my @found_devices = devspec2array("TYPE=MSwitch:FILTER=.msconfig=1");
        ##############
        if (
               @found_devices > 0
            && $defs{ $found_devices[0] }
            && ReadingsVal( $found_devices[0], 'status',
                'settings_nicht_anwenden' ) eq 'settings_anwenden'
          )
        {
            my $confighash = $defs{ $found_devices[0] };
            my $configtype = $confighash->{TYPE};
            if ( $configtype eq "MSwitch" ) {
                my $values = MSwitch_ConfigAttr_Inherited($found_devices[0]);
                for my $key (keys %$values) {
                    $attr{$name}{$key} = $values->{$key};
                }
            }
        }
        else {
            #setze alle attrs
            $attr{$name}{MSwitch_INIT}                = 'save';
            $attr{$name}{MSwitch_Eventhistory}        = '0';
            $attr{$name}{MSwitch_Safemode}            = $startsafemode;
            $attr{$name}{MSwitch_Help}                = '0';
            $attr{$name}{MSwitch_Debug}               = '0';
            $attr{$name}{MSwitch_Expert}              = '0';
            $attr{$name}{MSwitch_Delete_Delays}       = '1';
            $attr{$name}{MSwitch_Include_Devicecmds}  = '1';
            $attr{$name}{MSwitch_Include_Webcmds}     = '0';
            $attr{$name}{MSwitch_Include_MSwitchcmds} = '0';
            $attr{$name}{MSwitch_Include_MSwitchcmds} = '0';
            $attr{$name}{MSwitch_Extensions}          = '0';
            $attr{$name}{MSwitch_Mode}                = $startmode;
            $attr{$name}{MSwitch_generate_Events} = $MSwitch_generate_Events;
            fhem("attr $name room MSwitch_Devices");
        }
        my $timecond = gettimeofday() + 5;
        InternalTimer( $timecond, "MSwitch_check_init", $hash );
    }
    else {
    }
    return;
}

####################
sub MSwitch_UndoEnabled {
    my @found_devices = devspec2array("TYPE=MSwitch:FILTER=.msconfig=1");
    return @found_devices && ReadingsVal($found_devices[0], 'MSwitch_Undo', 'off') eq 'on';
}

sub MSwitch_UndoAvailable {
    my ($hash) = @_;
    return exists $data{MSwitch}{$hash}{undo}
        && defined $data{MSwitch}{$hash}{undotime}
        && $data{MSwitch}{$hash}{undotime} > time - $undotime;
}

sub MSwitch_Make_Undo($) {
    my ($hash) = @_;
    return unless MSwitch_UndoEnabled();
    my $lastversion = MSwitch_backup_this( $hash, 'undo' );
    $data{MSwitch}{$hash}{undo}     = $lastversion;
    $data{MSwitch}{$hash}{undotime} = time;
    return;
}

#####################################
# MSW_CONFIG_ATTR_CATALOG_V1: authoritative definitions and guarded transfer.
# Only the special configuration device can access these endpoints.
sub MSwitch_ConfigAttr_IsConfig {
    my ($hash) = @_;
    return ref($hash) eq 'HASH' && ($hash->{TYPE}//'') eq 'MSwitch'
        && ReadingsVal($hash->{NAME},'.msconfig','0') eq '1';
}

sub MSwitch_ConfigAttr_Map {
    my ($list) = @_;
    my %spec;
    for my $item (split /\s+/, ($list // '')) {
        my ($name,$type) = split /:/,$item,2;
        next unless defined $name && $name =~ /\A[A-Za-z][A-Za-z0-9_.-]*\z/;
        $spec{$name} = $type // '';
    }
    return \%spec;
}

sub MSwitch_ConfigAttr_Lists {
    my %lists = (normal=>MSwitch_ConfigAttr_Map($attrresetlist),
                 dummy=>MSwitch_ConfigAttr_Map($attrdummy),
                 activeDummy=>MSwitch_ConfigAttr_Map($attractivedummy));
    # These are standard FHEM attributes already supported by the Config device.
    for my $map (values %lists) {
        for my $name (qw(room icon devStateIcon stateFormat)) {
            $map->{$name} //= $name eq 'stateFormat' || $name eq 'devStateIcon' ? 'textField-long' : '';
        }
    }
    return \%lists;
}

sub MSwitch_ConfigAttr_Options {
    my ($name,$spec) = @_;
    return [] if !defined($spec) || $spec eq '';
    return [split /,/, $spec] if $name eq 'MSwitch_Language';
    return [] if $spec =~ /\A(?:textField(?:-long)?|multiple(?:-strict)?|slider|time|noArg)(?:,|\z)/;
    return [split /,/, $spec] if $spec =~ /,/;
    return [];
}

sub MSwitch_ConfigAttr_Defaultable {
    my ($name) = @_;
    # Only general policy settings can become defaults for EVERY new device.
    # Device-specific Perl, URLs, groups, event mappings and reset actions never
    # become automatic defaults just because a value was stored in the Config UI.
    return $name =~ /\A(?:room|icon|disable|useSetExtensions|MSwitch_(?:Language|Comments|Read_Log|Help|Debug|Expert|Delete_Delays|Include_Devicecmds|Modul_Mode|generate_Events|Include_Webcmds|Include_MSwitchcmds|Ignore_Types|Extensions|DeleteCMDs|Mode|Condition_Time|Selftrigger_always|Safemode|Startdelay|Eventhistory|Statistic|use_WebWidgets|Comment_to_Room|Eventhistory_to_Reading|Eventhistory_timestamp_to_Reading|Eventhistory_realtime_to_Reading|CMD_processing|Format_Lastdelay|Delay_Count|State_Counter|INIT|Switching_once))\z/ ? 1 : 0;
}

sub MSwitch_ConfigAttr_Risky {
    my ($name) = @_;
    return !MSwitch_ConfigAttr_Defaultable($name) ||
        $name =~ /\A(?:disable|MSwitch_(?:Mode|Selftrigger_always|INIT|State_Counter|Debug|Read_Log|Modul_Mode|Safemode|Switching_once|Extensions|Delete_Delays))\z/ ? 1 : 0;
}

sub MSwitch_ConfigAttr_Notes {
    my ($name) = @_;
    my %notes = (
        MSwitch_Mode=>'Switching to Dummy clears trigger data, delays and several attributes. Only transfer to one device at a time.',
        MSwitch_Selftrigger_always=>'Dummy with 0 uses the small attribute list; 1 enables the extended list. Native transition from 0 to 2 needs setting 1 first.',
        MSwitch_Modul_Mode=>'Changes which controls are available in the module interface.',
        MSwitch_Expert=>'Enables the expert interface; it does not change the declared attribute list.',
        MSwitch_generate_Events_selected=>'Selective events are effective when MSwitch_generate_Events is 0.',
        MSwitch_Eventhistory_to_Reading=>'Requires useful event history; 0 history disables historical storage.',
        MSwitch_Eventhistory_timestamp_to_Reading=>'Used in conjunction with event history.',
        MSwitch_Eventhistory_realtime_to_Reading=>'Used when history is written to a reading.',
        MSwitch_Activate_MSwitchcmds=>'Activates the global MSwitchcmd attribute; explicit device transfer only.',
        MSwitch_Include_MSwitchcmds=>'Includes MSwitch-specific commands; MSwitchcmd must be activated where required.',
        MSwitch_Sequenz_time=>'Relevant when MSwitch_Sequenz is configured.',
        MSwitch_ExtraktHTTPMapping=>'Relevant with MSwitch_ExtraktfromHTTP.',
        MSwitch_ExtraktHTTP_max=>'Limit for HTTP extraction; relevant with MSwitch_ExtraktfromHTTP.',
        MSwitch_Reset_EVT_CMD1_COUNT=>'Setting any value resets the CMD1 event counter immediately.',
        MSwitch_Reset_EVT_CMD2_COUNT=>'Setting any value resets the CMD2 event counter immediately.',
        MSwitch_SysExtension=>'Controls the system extension and widgets of the target device.',
        MSwitch_lastState=>'Contains device-specific state mappings.',
        MSwitch_INIT=>'Changes how the device configuration is persisted.',
        disable=>'1 deactivates the device and clears pending delays/timers; 0 activates it.',
        MSwitch_RandomTime=>'HH:MM:SS-HH:MM:SS, start earlier than end.',
        MSwitch_RandomNumber=>'Nonnegative integer.',
        MSwitchcmd=>'Global custom attribute enabled by MSwitch_Activate_MSwitchcmds; only transferable when declared on the target.',
        setList=>'Target-specific Set command definitions. Not automatic defaults.',
        readingList=>'Target-specific reading definitions. Not automatic defaults.',
        MSwitch_setList=>'Target-specific dynamic Set definitions. Not automatic defaults.'
    );
    return $notes{$name} // '';
}

sub MSwitch_ConfigAttr_CatalogMap {
    my $lists = MSwitch_ConfigAttr_Lists();
    my %all;
    for my $mode (qw(normal activeDummy dummy)) {
        for my $name (keys %{$lists->{$mode}}) {
            $all{$name}{$mode} = $lists->{$mode}{$name};
        }
    }
    # Dynamic, globally declared by the module only upon explicit activation.
    $all{MSwitchcmd} = {dynamic=>''};
    return \%all;
}

sub MSwitch_ConfigAttr_Text {
    my ($text) = @_;
    return '' if !defined $text;
    return "$text" if utf8::is_utf8($text);
    require Encode;
    my $copy = "$text";
    my $decoded = eval { Encode::decode('UTF-8',$copy,Encode::FB_CROAK()) };
    return defined($decoded) ? $decoded : "$text";
}

sub MSwitch_ConfigAttr_WireValue {
    my ($text) = @_;
    require Encode;
    return utf8::is_utf8($text) ? Encode::encode('UTF-8',$text) : "$text";
}

sub MSwitch_ConfigAttr_ValueError {
    my ($name,$spec,$value) = @_;
    return 'Invalid or oversized value' if !defined($value) || ref($value) || length($value)>20000 || $value =~ /\x00/;
    return '' if $value eq '';
    my $options = MSwitch_ConfigAttr_Options($name,$spec);
    return 'Value not supported for this mode' if @$options && !grep { $_ eq $value } @$options;
    if ($name eq 'MSwitch_RandomTime') {
        return 'Use HH:MM:SS-HH:MM:SS' unless $value =~ /\A((?:[01]\d|2[0-3]):[0-5]\d:[0-5]\d)-((?:[01]\d|2[0-3]):[0-5]\d:[0-5]\d)\z/ && $1 lt $2;
    }
    if ($name =~ /\A(?:MSwitch_RandomNumber|MSwitch_ExtraktHTTP_max)\z/) {
        return 'Use a nonnegative integer' unless $value =~ /\A\d+\z/;
    }
    return '';
}

sub MSwitch_ConfigAttr_ModeKey {
    my ($mode,$self) = @_;
    return $mode eq 'Dummy' ? ($self =~ /\A[12]\z/ ? 'activeDummy' : 'dummy') : 'normal';
}

sub MSwitch_ConfigAttr_Inherited {
    my ($config) = @_;
    my %values;
    my $lists = MSwitch_ConfigAttr_Lists();
    my $mode = ReadingsVal($config,'MSwitch_Mode',$startmode);
    $mode = $startmode unless $mode =~ /\A(?:Full|Notify|Toggle|Dummy)\z/;
    my $self = ReadingsVal($config,'MSwitch_Selftrigger_always','0');
    my $map = $lists->{MSwitch_ConfigAttr_ModeKey($mode,$self)};
    for my $name (keys %$map) {
        next unless MSwitch_ConfigAttr_Defaultable($name);
        my $value = ReadingsVal($config,$name,'');
        next if $value eq '' || MSwitch_ConfigAttr_ValueError($name,$map->{$name},$value) ne '';
        $values{$name} = $value;
    }
    return \%values;
}

sub MSwitch_ConfigAttr_TargetOK {
    my ($name) = @_;
    return defined($name) && !ref($name) && $name =~ /\A[A-Za-z0-9_][A-Za-z0-9_.-]{0,127}\z/
        && exists($defs{$name}) && ($defs{$name}{TYPE}//'') eq 'MSwitch'
        && !MSwitch_ConfigAttr_IsConfig($defs{$name})
        && ReadingsVal($name,'.change','') eq ''
        && ($defs{$name}{helper}{mode}//'') eq '';
}

sub MSwitch_ConfigAttr_Catalog {
    my ($hash) = @_;
    my $map = MSwitch_ConfigAttr_CatalogMap();
    my @attributes;
    for my $name (sort {
        (exists($map->{$a}{internal}) ? 1 : 0) <=> (exists($map->{$b}{internal}) ? 1 : 0)
        || MSwitch_ConfigAttr_Defaultable($b) <=> MSwitch_ConfigAttr_Defaultable($a)
        || lc($a) cmp lc($b)
    } keys %$map) {
        my $modes = $map->{$name};
        my %seen;
        my @options = grep { !$seen{$_}++ } map {@{MSwitch_ConfigAttr_Options($name,$modes->{$_})}} grep { exists $modes->{$_} } qw(normal activeDummy dummy);
        my $value = MSwitch_ConfigAttr_Text(ReadingsVal($hash->{NAME},$name,''));
        my $kind = @options ? 'enum' : (grep { $modes->{$_} eq 'textField-long' } keys %$modes) ? 'long' : 'text';
        push @attributes, {name=>$name,modes=>[grep { exists $modes->{$_} } qw(normal activeDummy dummy dynamic internal)],
            kind=>$kind,options=>\@options,value=>$value,defaultable=>MSwitch_ConfigAttr_Defaultable($name),
            risky=>MSwitch_ConfigAttr_Risky($name),readonly=>exists($modes->{internal})?1:0,note=>MSwitch_ConfigAttr_Notes($name)};
    }
    return {attributes=>\@attributes,devices=>[sort grep {MSwitch_ConfigAttr_TargetOK($_)} keys %defs]};
}

sub MSwitch_ConfigAttr_Defaults {
    my ($hash) = @_;
    # Preserve the Config device's existing valid preset, add module-defined basic defaults.
    my %preset = (
        MSwitch_Language => ((grep {$_ eq 'DE'} @MSwitch_UI_Available) ? 'DE' : $MSwitch_UI_Default),
        MSwitch_Comments=>'0',MSwitch_Read_Log=>'0',MSwitch_Help=>'1',MSwitch_Debug=>'1',
        MSwitch_Expert=>'0',MSwitch_Delete_Delays=>'1',MSwitch_Include_Devicecmds=>'1',
        MSwitch_Modul_Mode=>'0',MSwitch_generate_Events=>'0',MSwitch_Include_Webcmds=>'0',
        MSwitch_Include_MSwitchcmds=>'0',MSwitch_Ignore_Types=>join(' ',@doignore),
        MSwitch_Extensions=>'0',MSwitch_DeleteCMDs=>'automatic',MSwitch_Mode=>$startmode,
        MSwitch_Condition_Time=>'0',MSwitch_Selftrigger_always=>'0',MSwitch_Safemode=>"$startsafemode",
        MSwitch_Startdelay=>'10',MSwitch_Eventhistory=>'10',MSwitch_Statistic=>'0',
        MSwitch_use_WebWidgets=>'1',room=>'MSwitch_Devices',disable=>'0',
        MSwitch_INIT=>'save',MSwitch_CMD_processing=>$cmdprocessing
    );
    my $map = MSwitch_ConfigAttr_CatalogMap();
    for my $name (keys %$map) {
        next if exists($map->{$name}{internal});
        my $v = $preset{$name} // '';
        readingsSingleUpdate($hash,$name,$v,0);
    }
    return MSwitch_ConfigAttr_Catalog($hash);
}

sub MSwitch_ConfigAttr_Load {
    my ($hash,$source) = @_;
    return {error=>'Invalid source MSwitch device'} unless MSwitch_ConfigAttr_TargetOK($source);
    my $map = MSwitch_ConfigAttr_CatalogMap();
    for my $name (keys %$map) {
        next if exists($map->{$name}{internal});
        readingsSingleUpdate($hash,$name,$attr{$source}{$name}//'',0);
    }
    return MSwitch_ConfigAttr_Catalog($hash);
}

sub MSwitch_ConfigAttr_Store {
    my ($hash,$request) = @_;
    my ($name,$value) = @{$request}{qw(name value)};
    my $m = MSwitch_ConfigAttr_CatalogMap();
    return {error=>'Unsupported attribute'} unless defined($name) && !ref($name) && exists($m->{$name}) && !exists($m->{$name}{internal});
    my @valid = grep { MSwitch_ConfigAttr_ValueError($name,$m->{$name}{$_},$value) eq '' } keys %{$m->{$name}};
    return {error=>'Unsupported attribute value'} unless @valid;
    readingsSingleUpdate($hash,$name,MSwitch_ConfigAttr_WireValue($value),0);
    return {ok=>1};
}

sub MSwitch_ConfigAttr_Transfer {
    my ($hash,$request) = @_;
    my ($targets,$fields) = @{$request}{qw(devices fields)};
    return {error=>'Select target devices and attributes'} unless ref($targets) eq 'ARRAY' && @$targets && @$targets<=500 && ref($fields) eq 'ARRAY' && @$fields && @$fields<=100;
    my $catalog = MSwitch_ConfigAttr_CatalogMap();
    my (%values,%devices,@results);
    for my $f (@$fields) {
        return {error=>'Invalid attribute request'} unless ref($f) eq 'HASH';
        my ($name,$value) = @{$f}{qw(name value)};
        return {error=>'Unknown or read-only attribute'} unless defined($name) && !ref($name) && exists($catalog->{$name}) && !exists($catalog->{$name}{internal}) && !exists($values{$name});
        return {error=>'Unsupported attribute value: '.$name} unless grep {MSwitch_ConfigAttr_ValueError($name,$catalog->{$name}{$_},$value) eq ''} keys %{$catalog->{$name}};
        $values{$name} = $value;
    }
    my $requires = grep { MSwitch_ConfigAttr_Risky($_) || $values{$_} eq '' } keys %values;
    return {error=>'Explicit confirmation required for sensitive changes or deletion'} if $requires && ($request->{confirmed}//'') ne 'yes';
    for my $device (@$targets) {
        return {error=>'Invalid or duplicate target'} if !MSwitch_ConfigAttr_TargetOK($device) || $devices{$device}++;
    }
    return {error=>'Change mode or self-trigger on only one device at a time'} if @$targets>1 && (exists($values{MSwitch_Mode}) || exists($values{MSwitch_Selftrigger_always}));
    return {error=>'Mode and disable require an explicit value'} if grep {exists($values{$_}) && $values{$_} eq ''} qw(MSwitch_Mode disable MSwitch_Selftrigger_always);

    my %priority = (MSwitch_Mode=>10, MSwitch_Selftrigger_always=>20, MSwitch_Expert=>30, MSwitch_generate_Events=>31, MSwitch_Eventhistory=>32,
        MSwitch_Activate_MSwitchcmds=>33,MSwitch_ExtraktfromHTTP=>34,MSwitch_Sequenz=>35);
    my $lists = MSwitch_ConfigAttr_Lists();
    for my $device (@$targets) {
        my %p = %priority;
        $p{disable} = ($values{disable}//'') eq '1' ? 0 : 99;
        # On entering Dummy the native mode callback uses the pre-existing self-trigger value.
        if (($values{MSwitch_Mode}//'') eq 'Dummy' && AttrVal($device,'MSwitch_Mode',$startmode) ne 'Dummy' && exists($values{MSwitch_Selftrigger_always})) {
            $p{MSwitch_Selftrigger_always}=5;
        }
        my $failed_mode = 0;
        for my $name (sort {($p{$a}//50)<=>($p{$b}//50)||$a cmp $b} keys %values) {
            my $value = $values{$name};
            my $mode = AttrVal($device,'MSwitch_Mode',$startmode);
            my $self = AttrVal($device,'MSwitch_Selftrigger_always','0');
            my $modekey = MSwitch_ConfigAttr_ModeKey($mode,$self);
            my $actual = MSwitch_ConfigAttr_Map(getAllAttr($device));
            my $row = {device=>$device,attribute=>$name};
            my $reason='';
            if ($failed_mode) {
                $reason='Earlier mode change failed; remaining changes skipped';
            } elsif (!exists($actual->{$name}) || ($name ne 'MSwitchcmd' && !exists($lists->{$modekey}{$name}))) {
                $reason='Attribute unavailable in target mode';
            } elsif ($name eq 'MSwitch_Selftrigger_always' && $mode eq 'Dummy' && $self eq '0' && $value eq '2') {
                $reason='Set self-trigger to 1 before switching a Dummy from 0 to 2';
            } else {
                my $spec = $name eq 'MSwitchcmd' ? $actual->{$name} : $lists->{$modekey}{$name};
                $reason = MSwitch_ConfigAttr_ValueError($name,$spec,$value) || MSwitch_ConfigAttr_ValueError($name,$actual->{$name},$value);
            }
            if ($reason ne '') {
                $row->{status}='skipped'; $row->{message}=$reason;
                $failed_mode=1 if $name eq 'MSwitch_Mode' || $name eq 'MSwitch_Selftrigger_always';
            } else {
                my $before = exists($attr{$device}{$name}) ? MSwitch_ConfigAttr_Text($attr{$device}{$name}) : undef;
                if (($value eq '' && !defined($before)) || ($value ne '' && defined($before) && $before eq $value && $name !~ /\AMSwitch_Reset_EVT_CMD[12]_COUNT\z/)) {
                    $row->{status}='unchanged';
                } else {
                    # Analyze ONE normal attribute command, never AnalyzeCommandChain with
                    # arbitrary attribute text. Normal FHEM validation/AttrFn still runs.
                    my $command = $value eq '' ? "deleteattr $device $name" : "attr $device $name ".MSwitch_ConfigAttr_WireValue($value);
                    my $error = eval { AnalyzeCommand($hash->{CL},$command) };
                    my $exception = $@;
                    my $after = exists($attr{$device}{$name}) ? MSwitch_ConfigAttr_Text($attr{$device}{$name}) : undef;
                    if ($exception || (defined($error) && $error ne '' && $error ne 'OK') || ($value eq '' ? defined($after) : (!defined($after) || $after ne $value))) {
                        $row->{status}='error';
                        $row->{message}=MSwitch_ConfigAttr_Text($exception || $error || 'Attribute value not confirmed by FHEM');
                        $failed_mode=1 if $name eq 'MSwitch_Mode' || $name eq 'MSwitch_Selftrigger_always';
                    } else { $row->{status}='applied'; }
                }
            }
            push @results,$row;
        }
    }
    my %counts;
    $counts{$_->{status}}++ for @results;
    return {results=>\@results,counts=>\%counts};
}

sub MSwitch_ConfigAttr_API {
    my ($hash,$cmd,@args) = @_;
    my $result;
    if (!MSwitch_ConfigAttr_IsConfig($hash)) {
        $result={error=>'Only available on MSwitch_Config'};
    } elsif ($cmd eq 'configAttributes') {
        $result=MSwitch_ConfigAttr_Catalog($hash);
    } elsif ($cmd eq 'configAttrDefaults' && !@args) {
        $result=MSwitch_ConfigAttr_Defaults($hash);
    } elsif ($cmd eq 'configAttrLoad' && @args==1) {
        $result=MSwitch_ConfigAttr_Load($hash,$args[0]);
    } elsif ($cmd =~ /\A(?:configAttrStore|configAttrTransfer)\z/ && @args==1 && defined($args[0]) && length($args[0])<=600000 && $args[0]=~/\A(?:[a-fA-F0-9]{2})+\z/) {
        my $request=eval { JSON->new->utf8->decode(pack('H*',$args[0])) };
        $result=ref($request) eq 'HASH' ? ($cmd eq 'configAttrStore' ? MSwitch_ConfigAttr_Store($hash,$request) : MSwitch_ConfigAttr_Transfer($hash,$request)) : {error=>'Invalid request'};
    } else { $result={error=>'Invalid configuration request'}; }
    return JSON->new->ascii->canonical->encode($result);
}


sub MSwitch_Get($$@) {
    my ( $hash, $name, $opt, @args ) = @_;
    return MSwitch_ConfigAttr_API($hash,$opt,@args) if defined($opt) && $opt eq 'configAttributes';
    my $ret;
    if (defined($opt)) {
        return MSwitch_Generator_Open($hash, @args) if $opt eq 'deviceAssistant';
        return MSwitch_Generator_Legacy_Request($hash, @args) if $opt eq 'generatorLegacyOpen';
        return MSwitch_Generator_Legacy_Cancel($hash) if $opt eq 'generatorLegacyCancel';
        return MSwitch_Generator_Embedded_Open($hash,@args) if $opt eq 'generatorImportOpen';
        return MSwitch_Generator_Embedded_Close($hash,@args) if $opt eq 'generatorImportClose';
    }
    if (defined($opt) && $opt =~ /\A(?:generatorDevices|generatorEvents|generatorCommands|generatorPreview)\z/) {
        return MSwitch_Generator_Get($hash, $opt, @args);
    }
    if ( ReadingsVal( $name, '.change', '' ) ne '' ) {
        return "Unknown argument, choose one of ";
    }
    return "\"get $name\" needs at least one argument" unless ( defined($opt) );

#####################################
    my $KLAMMERFEHLER;
    my $CONDTRUE;
    my $CONDTRUE1;
    my $KLARZEITEN;
    my $READINGSTATE;
    my $NOREADING;
    my $INHALT;
    my $INCOMMINGSTRING;
    my $STATEMENTPERL;
    my $SYNTAXERROR;
    my $DELAYDELETE;
    my $NOTIMER;
    my $SYSTEMZEIT;
    my $SCHALTZEIT;
    my $EXECUTEDCMD;
    my $WARNINGS;
    my $WARNINGSOUT;

    my $texts = MSwitch_UI_Texts(MSwitch_UI_Language($name));
    $KLAMMERFEHLER = $texts->{KLAMMERFEHLER};
    $CONDTRUE = $texts->{CONDTRUE};
    $CONDTRUE1 = $texts->{CONDTRUE1};
    $KLARZEITEN = $texts->{KLARZEITEN};
    $READINGSTATE = $texts->{READINGSTATE};
    $NOREADING = $texts->{NOREADING};
    $INHALT = $texts->{INHALT};
    $INCOMMINGSTRING = $texts->{INCOMMINGSTRING};
    $STATEMENTPERL = $texts->{STATEMENTPERL};
    $SYNTAXERROR = $texts->{SYNTAXERROR};
    $DELAYDELETE = $texts->{DELAYDELETE};
    $NOTIMER = $texts->{NOTIMER};
    $SYSTEMZEIT = $texts->{SYSTEMZEIT};
    $SCHALTZEIT = $texts->{SCHALTZEIT};
    $EXECUTEDCMD = $texts->{EXECUTEDCMD};
    $WARNINGS = $texts->{WARNINGS};
    $WARNINGSOUT = $texts->{WARNINGSOUT};



#################################################

    if ( $opt eq 'extcmd' ) 
	{
        my $typ            = $args[0];
        my $cs             = $args[1];
        my $incommingevent = $args[2];
        delete $hash->{helper}{aktevent};
        if ( $incommingevent ne "no_trigger" ) 
		{
            $hash->{helper}{aktevent} = $incommingevent;
        }

		my $typcmd;

        if ( $typ ne "FreeCmd" ) 
		{
            my $cs = $args[1];
            $cs =~ s/#\[sp\]/ /g;
            my $exec = "set " . $args[0] . " " . $cs;
            $exec = MSwitch_dec( $hash, $exec );
            my $errorout = "<small>$WARNINGS:<br>";
            my $errors = AnalyzeCommandChain( undef, $exec );
            if ( defined($errors) and $errors ne "OK" ) 
			{
                $errorout .= $errors;
            }
            else 
			{
                $errorout .= "$WARNINGSOUT";
            }
            delete $hash->{helper}{aktevent};
            return "<small>$EXECUTEDCMD:</small><br><br>$exec<br><br>$errorout";
        }
		
        else 
		{
            my $cs = $args[1];
	MSwitch_LOG( $name, 6,"----- CS> $cs " . __LINE__ );		

            if ( $cs =~ m/^(\{)(.*)(\})/s )
			{


	MSwitch_LOG( $name, 6,"PERLMODE" . __LINE__ );
                #perlmod
                $cs =~ s/#\[sp\]/ /g;
                $cs =~ s/#\[se\]/;/g;
                $cs =~ s/#\[nl\]//g;
				$cs =~ s/#\[pr\]/%/g;
                $cs = MSwitch_dec( $hash, $cs );
                $cs = MSwitch_makefreecmd( $hash, $cs );

                my $errorout = "<small>$WARNINGS:<br>";
                my $errors   = eval($cs);
                if ( defined($errors) and $errors ne "OK" ) {
                    $errorout .= $errors;
                }
                else {
                    $errorout .= "$WARNINGSOUT";
                }
                delete $hash->{helper}{aktevent};
                $cs =~ s/;/;<br>/g;
                $cs =~ s/^{/{<br>/g;
                $cs =~ s/}$/}<br>/g;
                return
                  "<small>$EXECUTEDCMD (Perlmode):</small><br><br>$cs<br><br>$errorout";
                return "ok";
            }
            else 
			{
                #fhemmode
				MSwitch_LOG( $name, 6,"FHEMMODE" . __LINE__ );
                $cs =~ s/#\[sp\]/ /g;
                $cs =~ s/#\[se\]/;/g;
                $cs =~ s/#\[nl\]//g;
				$cs =~ s/#\[pr\]/%/g;
                my $exec     = $cs;
                my $errorout = "<small>$WARNINGS:<br>";
				my $errors;
				my $newexec;	
					
			if ( AttrVal( $name, 'MSwitch_CMD_processing', $cmdprocessing ) eq "block" )
			{
				$typcmd= "MSwitch_CMD_processing -> block";
				$exec = MSwitch_dec( $hash, $cs );
                $errors = AnalyzeCommandChain( undef, $exec );
				$newexec.=$exec;
			}

				if ( AttrVal( $name, 'MSwitch_CMD_processing', $cmdprocessing ) eq "line" )
							{
								$typcmd= "MSwitch_CMD_processing -> line";
								my @lines = split( /;/, $exec );	
								 for my $einzelline (@lines) 
								 {
									$einzelline = MSwitch_dec( $hash, $einzelline );
									$errors.= AnalyzeCommandChain( undef, $einzelline );
									$newexec.=$einzelline.";";
								 }
							}

                if ( defined($errors) and $errors ne "OK" ) 
				{
                    $errorout .= $errors;
                }
                else {
                    $errorout .= "$WARNINGSOUT";
                }
                 delete $hash->{helper}{aktevent};
                $newexec =~ s/;/;<br>/g;
                $newexec =~ s/^{/{<br>/g;
                $newexec =~ s/}$/}<br>/g;
                return "<small>$EXECUTEDCMD (Fhemmode):<br>$typcmd</small><br><br>$newexec<br><br>$errorout";
            }
        }
        return;
    }
####################
    if ( $opt eq 'statistics' ) {
        my $return = MSwitch_Get_Statistik($hash);
        return $return;
    }

####################
    if ( $opt eq 'MSwitch_preconf' ) {
        MSwitch_setconfig( $hash, $args[0] );
        return
          "MSwitch_preconfig for $name has loaded.\nPlease refresh device.";
    }

####################
    if ( $opt eq 'Eventlog' ) {
        $ret = MSwitch_Eventlog( $hash, $args[0] );
        return $ret;
    }
####################

    if ( $opt eq 'restore_MSwitch_Data' ) {
        $ret = MSwitch_restore_this( $hash, "backupfile" );
        return $ret;
    }

####################



####################
    if ( $opt eq 'checkevent' ) {
        $ret = MSwitch_Check_Event( $hash, $args[0] );
        return $ret;
    }
####################
    if ( $opt eq 'deletesinglelog' ) {
        $ret = MSwitch_delete_singlelog( $hash, $args[0] );
        return $ret;
    }
####################
    if ( $opt eq 'config' ) {
        $ret = MSwitch_Getconfig( $hash, $args[0] );
        return $ret;
    }
####################
    if ( $opt eq 'support_info' ) {
        $ret = MSwitch_Getsupport($hash);
        return $ret;
    }
####################
    if ( $opt eq 'sysextension' ) {
        $ret = MSwitch_Sysextension($hash);
        return $ret;
    }
####################
    if ( $opt eq 'checkcondition' ) {

		$args[0]=MSwitch_Asc($args[0]);

        my ( $condstring, $eventstring ) = split( /\|/, $args[0] );

		$eventstring =~ s/#\[sp\]/ /g;
		$condstring =~ s/#\[sp\]/ /g;
		$condstring =~ s/\(DAYS\)/|/g;

        my @eventteile = split( /:/, $eventstring );

        if ( @eventteile == 2 ) {
            if ( !defined $eventteile[0] ) { $eventteile[0] = ""; }
            if ( !defined $eventteile[1] ) { $eventteile[1] = ""; }
            $hash->{helper}{evtparts}{parts}    = 3;
            $hash->{helper}{evtparts}{device}   = ".*";
            $hash->{helper}{evtparts}{evtpart1} = ".*";
            $hash->{helper}{evtparts}{evtpart2} = $eventteile[0];
            $hash->{helper}{evtparts}{evtpart3} = $eventteile[1];
            $hash->{helper}{evtparts}{evtfull}  = ".*:" . $eventstring;
            $hash->{helper}{evtparts}{event} =
              $eventteile[0] . ":" . $eventteile[1];
            $eventstring = $hash->{helper}{evtparts}{evtfull};
        }
        else {

            if ( !defined $eventteile[0] ) { $eventteile[0] = ""; }
            if ( !defined $eventteile[1] ) { $eventteile[1] = ""; }
            if ( !defined $eventteile[2] ) { $eventteile[2] = ""; }

            $hash->{helper}{evtparts}{parts}    = 3;
            $hash->{helper}{evtparts}{device}   = $eventteile[0];
            $hash->{helper}{evtparts}{evtpart1} = $eventteile[0];
            $hash->{helper}{evtparts}{evtpart2} = $eventteile[1];
            $hash->{helper}{evtparts}{evtpart3} = $eventteile[2];
            $hash->{helper}{evtparts}{evtfull}  = $eventstring;
            $hash->{helper}{evtparts}{event} =
              $eventteile[1] . ":" . $eventteile[2];
        }

        my $ret1 = MSwitch_checkcondition( $condstring, $name, $eventstring );
        my $condstring1 = $hash->{helper}{conditioncheck};
        my $condstring2 = $hash->{helper}{conditioncheck1};
        my $errorstring = $hash->{helper}{conditionerror};
        if ( !defined $errorstring ) { $errorstring = '' }

        $condstring1 =~ s/</\&lt\;/g;
        $condstring1 =~ s/>/\&gt\;/g;
        $condstring2 =~ s/</\&lt\;/g;
        $condstring2 =~ s/>/\&gt\;/g;
        $errorstring =~ s/</\&lt\;/g;
        $errorstring =~ s/>/\&gt\;/g;

        if ( $errorstring ne '' && $condstring1 ne 'Klammerfehler' ) {
            $ret1 =
                '<div style="color: #FF0000">'
              . $SYNTAXERROR . '<br>'
              . $errorstring
              . '</div><br>';
        }
        elsif ( $condstring1 eq 'Klammerfehler' ) {
            $ret1 =
                '<div style="color: #FF0000">'
              . $SYNTAXERROR . '<br>'
              . $KLAMMERFEHLER
              . '</div><br>';
        }
        else {
            if ( $ret1 eq 'true' ) {
                $ret1 = "<div style=\"color: #2cc703\">" . $CONDTRUE . "</div>";
            }
            if ( $ret1 eq 'false' ) {
                $ret1 =
                  "<div style=\"color: #FF0000\">" . $CONDTRUE1 . "</div>";
            }
        }
        $condstring =~ s/~/ /g;
        my $condmarker = $condstring1;
        my $x          = 0;              # exit
        while ( $condmarker =~ m/(.*)(\d{10})(.*)/ ) {
            $x++;                        # exit
            last if $x > 20;             # exit
            my $timestamp = FmtDateTime($2);
            my ( $st1, $st2 ) = split( / /, $timestamp );
            $condmarker = $1 . $st2 . $3;
        }

        my $test  = $condstring1;
        my $test1 = $condstring2;
        $test =~ s/ //g;
        $test1 =~ s/ //g;

        $ret =
            $INCOMMINGSTRING
          . "<br><small>$condstring</small><br><br>"
          . $STATEMENTPERL
          . "<br><small>$condstring2";
        $ret .= "<br>$condstring1</small><br>" if $test ne $test1;
        $ret .= "</small><br>" if $test eq $test1;

        $ret .= "<br>";

        $ret .= $KLARZEITEN . "<br><small>$condmarker</small><br><br>"
          if $x > 0;
        $ret .= "<u>" . $ret1 . "</u>";
        my $condsplit = $condmarker;
        my $reads     = '<br><br>' . $READINGSTATE . '<br>';
        $x = 0;    # exit

### old

        while ( $condsplit =~
m/(.*)(ReadingsVal|ReadingsNum|ReadingsAge|AttrVal|InternalVal)(.*?\))(.*)/
          )
        {
            my $readname      = $2 . $3;
            my $readinginhalt = eval $readname;
            $condsplit = $1 . $4;
            $x++;    # exit
            last if $x > 20;
            $reads .=
                "<small>- "
              . $readname . " -> "
              . $readinginhalt
              . "</small><br>";
        }
        for my $key ( keys %{ $data{MSwitch}{$hash}{condition} } ) {
            $reads .=
              "<small>- $data{MSwitch}{$hash}{condition}{$key}</small><br>";
            $x++;
        }
        delete $data{MSwitch}{$hash}{condition};
        $ret .= $reads if $x > 0;

## anzeige funktionserkennung
        if ( defined $hash->{helper}{eventhistory}{DIFFERENCE} ) {
            $ret .= "<br>";
            $ret .= $hash->{helper}{eventhistory}{DIFFERENCE};
            $ret .= "<br>";
            delete $hash->{helper}{eventhistory}{DIFFERENCE};
        }

        if ( defined $hash->{helper}{eventhistory}{TENDENCY} ) {
            $ret .= "<br>";
            $ret .= $hash->{helper}{eventhistory}{TENDENCY};
            $ret .= "<br>";
            delete $hash->{helper}{eventhistory}{TENDENCY};
        }

        if ( defined $hash->{helper}{eventhistory}{AVERAGE} ) {
            $ret .= "<br>";
            $ret .= $hash->{helper}{eventhistory}{AVERAGE};
            $ret .= "<br>";
            delete $hash->{helper}{eventhistory}{AVERAGE};
        }

        if ( defined $hash->{helper}{eventhistory}{INCREASE} ) {
            $ret .= "<br>";
            $ret .= $hash->{helper}{eventhistory}{INCREASE};
            $ret .= "<br>";
            delete $hash->{helper}{eventhistory}{INCREASE};
        }

        my $err1;
        my $err2;

        if ( $errorstring ne '' ) {
            ( $err1, $err2 ) = split( /near /, $errorstring );
            chop $err2;
            chop $err2;
            $err2 = substr( $err2, 1 );
            $ret =~ s/$err2/<span style="color: #FF0000">$err2<\/span>/ig;
        }
        $hash->{helper}{conditioncheck} = '';
        $hash->{helper}{conditionerror} = '';
        return "<span style=\"font-size: medium\">" . $ret . "<\/span>";
    }

    #################################################
    if ( $opt eq 'HTTPresponse' ) {
        my $inhalt = $data{MSwitch}{$name}{HTTPresponse};
        my $window =
            "<textarea cols='120' rows='30'>"
          . $data{MSwitch}{$name}{HTTPresponse}
          . "</textarea>";

        if (
            length($inhalt) < 1 )    # wenn ein Fehler bei der HTTP Abfrage aufgetreten ist
        {
            return "<html>Keine Daten vorhanden</html>";
        }
        return "<html><span style=\"font-size: medium\">" . $window
          . "<\/span></html>";
    }

    #################################################

    if ( $opt eq 'active_timer' && $args[0] eq 'delete' ) {
        MSwitch_Clear_timer($hash);
        MSwitch_Createtimer($hash);
        MSwitch_Delete_Delay( $hash, 'all' );
        $ret .= "<br>" . $DELAYDELETE . "<br>";
        return $ret;
    }

#################################################

    if ( $opt eq 'active_timer' && $args[0] eq 'show' ) {
        if ( defined $hash->{helper}{wrongtimespec}
            and $hash->{helper}{wrongtimespec} ne "" )
        {
            $ret = $hash->{helper}{wrongtimespec};
            $ret .= "<br>" . $NOTIMER . "<br>";
            return $ret;
        }

        if ( ReadingsVal( $name, 'timer', 'on' ) eq "off" ) {
            $ret .= "<br>Timersteuerung ist deaktiviert<br>";
            return $ret;
        }
        $ret .= "<div nowrap>" . $SYSTEMZEIT . " " . localtime() . "</div><hr>";
        $ret .= "<div nowrap>" . $SCHALTZEIT . "</div><hr>";

        #timer
        my $timehash = $hash->{helper}{timer};

        for my $a ( sort keys %$timehash ) {
            my @string  = split( /-/,  $hash->{helper}{timer}{$a} );
            my @string1 = split( /ID/, $string[1] );
            my $number  = $string1[0];
            my $id      = $string1[1];
            my $arg     = "noArg";

            if ( defined $string[2] ) {
                $arg = $string[2];
            }

            my $time = FmtDateTime( $string[0] );
            my @timers = split( /,/, $a );
            if ( $number eq '1' ) {
                $ret .=
                    "<div nowrap>"
                  . $time
                  . " switch MSwitch on + execute 'on' cmds</div>";
            }
            if ( $number eq '2' ) {
                $ret .=
                    "<div nowrap>"
                  . $time
                  . " switch MSwitch off + execute 'off' cmds</div>";
            }
            if ( $number eq '3' ) {
                $ret .=
                    "<div nowrap>"
                  . $time
                  . " execute 'cmd1' commands only</div>";
            }
            if ( $number eq '4' ) {
                $ret .=
                    "<div nowrap>"
                  . $time
                  . " execute 'cmd2' commands only</div>";
            }

            if ( $number eq '9' ) {
                $ret .=
                    "<div nowrap>"
                  . $time
                  . " execute 'cmd1+cmd2' commands only</div>";
            }

            if ( $number eq '10' ) {
                $ret .=
                    "<div nowrap>"
                  . $time
                  . " execute 'cmd1+cmd2' commands with ID "
                  . $id
                  . " only</div>";
            }

            if ( $number eq '5' ) {
                $ret .=
                    "<div nowrap>"
                  . $time
                  . " neuberechnung aller Schaltzeiten </div>";
            }

            if ( $number eq '51' ) {
                $ret .=
                    "<div nowrap>"
                  . $time
                  . " nachberechnung der Schaltzeiten (holiday-einbindung)</div>";
            }

            if ( $number eq '52' ) {
                $ret .= "<div nowrap>" . $time . " Reset State Counter</div>";
            }

            if ( $number eq '6' ) {
                $ret .=
                    "<div nowrap>"
                  . $time
                  . " execute 'cmd1' commands with ID "
                  . $id
                  . " only</div>";
            }
            if ( $number eq '7' ) {
                $ret .=
                    "<div nowrap>"
                  . $time
                  . " execute 'cmd2' commands from ID "
                  . $id
                  . " only</div>";
            }

            $ret .=
"<div nowrap>&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;Argument: $arg </div>";

        }

        if ( ReadingsVal( $name, 'timer', 'on' ) eq "off" ) {
            $ret .= "<div nowrap><br>Timer sind deaktiviert.</div>";
        }

        #delays
        $ret .= "<br>&nbsp;<br><div nowrap>aktive Delays:</div><hr>";
        $timehash = $hash->{helper}{delaydetails};

        for my $a ( sort keys %$timehash ) {
            my $time = FmtDateTime($a);
            my @timers = split( /#\[tr\]/, $a );
            $ret .= "<div nowrap><strong>Ausführungszeitpunkt:</strong> "
              . $time . "<br>";
            $ret .= "<strong>Indikator: </strong>"
              . $hash->{helper}{delaydetails}{$a}{Indikator} . "<br>";
            $ret .= "<strong>Name: </strong>"
              . $hash->{helper}{delaydetails}{$a}{name} . "<br>";
            $ret .= "<strong>auszuführender Befehl:</strong><br>"
              . $hash->{helper}{delaydetails}{$a}{cmd} . "<br>";
            $ret .= "</div><hr>";
        }

        if (  $ret ne "<div nowrap>"
            . $SCHALTZEIT
            . "</div><hr><div nowrap>aktive Delays:</div><hr>" )
        {
            return $ret;
        }
        return
"<span style=\"font-size: medium\">Keine aktiven Delays/Ats gefunden <\/span>";
    }

####
    my $statistic = "";
    my $assistant_get = MSwitch_Generator_Eligible($hash) ? 'deviceAssistant:noArg' : '';
    my $typ = ReadingsVal( $name, '.msconfig', '0' );

    if ( AttrVal( $name, 'MSwitch_Statistic', "0" ) == 1 ) {
        $statistic = "statistics:noArg";
    }
#######
    my $extension = '';
    if ( AttrVal( $name, 'MSwitch_SysExtension', "0" ) =~ m/(1|2)/s ) {
        $extension = 'sysextension:noArg';
    }

### modulmode - no sets

    if ( AttrVal( $name, 'MSwitch_Modul_Mode', "0" ) eq '1' ) {
        return "Unknown argument $opt, choose one of config:noArg support_info:noArg active_timer:show sysextension:noArg $statistic $assistant_get";
    }

#######

    if ( AttrVal( $name, 'MSwitch_Mode', 'Notify' ) eq "Dummy" ) {
        if ( AttrVal( $name, "MSwitch_Selftrigger_always", 0 ) > 0 ) {
            return
"Unknown argument $opt, choose one of HTTPresponse:noArg Eventlog:timeline,clear config:noArg support_info:noArg restore_MSwitch_Data:noArg active_timer:show,delete $extension $statistic $assistant_get";
        }
        else {
            return
"Unknown argument $opt, choose one of support_info:noArg restore_MSwitch_Data:noArg $extension $statistic $assistant_get";
        }
    }

    if ( ReadingsVal( $name, '.lock', 'undef' ) ne "undef" ) {
        return
"Unknown argument $opt, choose one of HTTPresponse:noArg support_info:noArg active_timer:show,delete config:noArg restore_MSwitch_Data:noArg $statistic $assistant_get";
    }
    else {
        return
"Unknown argument $opt, choose one of HTTPresponse:noArg Eventlog:sequenzformated,timeline,clear support_info:noArg config:noArg active_timer:show,delete restore_MSwitch_Data:noArg $extension $statistic $assistant_get";
    }
}

###########################################################

sub MSwitch_Get_Statistik($) {
    my ($hash) = @_;
    my $re = "";
    if ( !exists $hash->{helper}{statistics}{starttime} ) {
        return "noch keine Daten aufgezeichnet!";
    }

    if ( !exists $hash->{helper}{statistics} ) {
        return "noch keine Daten aufgezeichnet!";
    }

    my $starttime = $hash->{helper}{statistics}{starttime};
    my $akttime   = time;
    my $readtime  = $akttime - $starttime;
    my ( $Stunden, $Minuten, $Sekunden ) = (
        int( $readtime / 3600 ),
        int( ( $readtime % 3600 ) / 60 ),
        $readtime % 60
    );

    $Stunden  = sprintf( "%02d", $Stunden );
    $Minuten  = sprintf( "%02d", $Minuten );
    $Sekunden = sprintf( "%02d", $Sekunden );

    my $typeoption = "";
    my $inhalt     = $hash->{helper}{statistics}{notifyloop_incomming_types};
    my %sort;
    for my $a ( keys %$inhalt )

    {
        $sort{$a} = $hash->{helper}{statistics}{notifyloop_incomming_types}{$a};
    }
    for my $key ( reverse sort { $sort{$a} <=> $sort{$b} } keys %sort ) {
        $typeoption .=
            "<option value=\"\">"
          . $key
          . " - Zugriffe: "
          . $sort{$key}
          . "</option>";
    }

    my $typenames = "";
    $inhalt = $hash->{helper}{statistics}{notifyloop_incomming_names};
    my %sort1;
    for my $a ( keys %$inhalt )

    {
        $sort1{$a} =
          $hash->{helper}{statistics}{notifyloop_incomming_names}{$a};
    }
    for my $key ( reverse sort { $sort1{$a} <=> $sort1{$b} } keys %sort1 ) {
        $typenames .=
            "<option value=\"\">"
          . $key
          . " - Zugriffe: "
          . $sort1{$key}
          . "</option>";
    }

    my $unused = "";
    $inhalt = $hash->{helper}{statistics}{eventloop}{unused};
    my %sort2;
    for my $a ( keys %$inhalt )

    {
        $sort2{$a} = $hash->{helper}{statistics}{eventloop}{unused}{$a};
    }
    for my $key ( reverse sort { $sort2{$a} <=> $sort2{$b} } keys %sort2 ) {
        $unused .=
            "<option value=\"\">"
          . $key
          . " - Zugriffe: "
          . $sort2{$key}
          . "</option>";
    }

    $re .= "<table>";

    $re .= "<tr>";
    $re .=
        "<td colspan = \"3\">Aufzeichnungsbeginn: "
      . FmtDateTime($starttime)
      . "<\/td>";
    $re .= "<\/tr>";

    $re .= "<tr>";
    $re .= "<td colspan = \"3\">Messzeit: $Stunden:$Minuten:$Sekunden<\/td>";
    $re .= "<\/tr>";

    $re .= "<tr>";
    $re .= "<td colspan = \"3\"><hr><\/td>";
    $re .= "<\/tr>";

    $re .= "<tr>";
    $re .= "<td>{Notify_FN} gesamtanzahll eingehender Eventpakete:<\/td>";
    $re .= "<td>&nbsp;&nbsp;&nbsp;<\/td>";
    $re .=
      "<td> " . $hash->{helper}{statistics}{notifyloop_incomming} . "<\/td>";
    $re .= "</tr>";

    $re .= "<tr>";
    $re .= "<td>{Notify_FN} Systemprüfung - passiert:<\/td>";
    $re .= "<td>&nbsp;&nbsp;&nbsp;<\/td>";
    $re .= "<td> "
      . $hash->{helper}{statistics}{notifyloop_firsttest_passed}
      . "<\/td>";
    $re .= "<\/tr>";

    $re .= "<tr>";
    $re .= "<td>{Notify_FN} von Startdelay blockiert: <\/td>";
    $re .= "<td>&nbsp;&nbsp;&nbsp;<\/td>";
    $re .= "<td> "
      . $hash->{helper}{statistics}{notifyloop_startdelay_blocked}
      . "<\/td>";
    $re .= "</tr>";

    $re .= "<tr>";
    $re .= "<td>{Notify_FN} erste Minute nach Systemstart: <\/td>";
    $re .= "<td>&nbsp;&nbsp;&nbsp;<\/td>";
    $re .= "<td> "
      . $hash->{helper}{statistics}{notifyloop_incomming_firstminute}
      . "<\/td>";
    $re .= "</tr>";

    $re .= "<tr>";
    $re .= "<td>{Notify_FN} Safemode 2 aktiviert:<\/td>";
    $re .= "<td>&nbsp;&nbsp;&nbsp;<\/td>";
    $re .=
      "<td> " . $hash->{helper}{statistics}{safemode_2_blocking_on} . "<\/td>";
    $re .= "<\/tr>";

    $re .= "<tr>";
    $re .= "<td>{Notify_FN} von Wait blockiert:<\/td>";
    $re .= "<td>&nbsp;&nbsp;&nbsp;<\/td>";
    $re .=
      "<td> " . $hash->{helper}{statistics}{notifyloop_wait_blocked} . "<\/td>";
    $re .= "<\/tr>";

    $re .= "<tr>";
    $re .= "<td>{Notify_FN} eingehende Events TYPES :<\/td>";
    $re .= "<td>&nbsp;&nbsp;&nbsp;<\/td>";
    $re .=
      "<td><select style=\"disabled\" >" . $typeoption . "\/<select><\/td>";
    $re .= "<\/tr>";

    $re .= "<tr>";
    $re .= "<td>{Notify_FN} eingehende Events NAMES :<\/td>";
    $re .= "<td>&nbsp;&nbsp;&nbsp;<\/td>";
    $re .= "<td><select style=\"disabled\" >" . $typenames . "\/<select><\/td>";
    $re .= "<\/tr>";

    $re .= "<tr>";
    $re .= "<td>{Notify_FN} von GREP blockierte Eventpakete :<\/td>";
    $re .= "<td>&nbsp;&nbsp;&nbsp;<\/td>";
    $re .= "<td> "
      . $hash->{helper}{statistics}{notifyloop_blocked_from_grep}
      . "<\/td>";
    $re .= "<\/tr>";

    $re .= "<tr>";
    $re .=
      "<td>{Notify_FN} von GREP gefilterte Einzelvents aus Paketen :<\/td>";
    $re .= "<td>&nbsp;&nbsp;&nbsp;<\/td>";
    $re .= "<td> " . $hash->{helper}{statistics}{sortout_from_grep} . "<\/td>";
    $re .= "<\/tr>";

    $re .= "<tr>";
    $re .= "<td colspan = \"3\"><hr><\/td>";
    $re .= "<\/tr>";

    $re .= "<tr>";
    $re .= "<td>{Event_LOOP} ankommend: <\/td>";
    $re .= "<td>&nbsp;&nbsp;&nbsp;<\/td>";
    $re .=
      "<td> " . $hash->{helper}{statistics}{eventloop_incomming} . "<\/td>";
    $re .= "<\/tr>";

    $re .= "<tr>";
    $re .= "<td>{Event_LOOP} JasonFormat - blocked: <\/td>";
    $re .= "<td>&nbsp;&nbsp;&nbsp;<\/td>";
    $re .=
      "<td> " . $hash->{helper}{statistics}{eventloop_jason_blocked} . "<\/td>";
    $re .= "<\/tr>";

    $re .= "<tr>";
    $re .= "<td>{Event_LOOP} Auslösebedingung - passed: <\/td>";
    $re .= "<td>&nbsp;&nbsp;&nbsp;<\/td>";
    $re .= "<td> "
      . $hash->{helper}{statistics}{eventloop_firstcondition_passed}
      . "<\/td>";
    $re .= "<\/tr>";

    $re .= "<tr>";
    $re .= "<td>{Event_LOOP} Verteilt auf CMD1: <\/td>";
    $re .= "<td>&nbsp;&nbsp;&nbsp;<\/td>";
    $re .= "<td> " . $hash->{helper}{statistics}{eventloop_cmd1} . "<\/td>";
    $re .= "<\/tr>";

    $re .= "<tr>";
    $re .= "<td>{Event_LOOP} Verteilt auf CMD2: <\/td>";
    $re .= "<td>&nbsp;&nbsp;&nbsp;<\/td>";
    $re .= "<td> " . $hash->{helper}{statistics}{eventloop_cmd2} . "<\/td>";
    $re .= "<\/tr>";

    $re .= "<tr>";
    $re .= "<td>{Event_LOOP} Verteilt auf CMD3: <\/td>";
    $re .= "<td>&nbsp;&nbsp;&nbsp;<\/td>";
    $re .= "<td> " . $hash->{helper}{statistics}{eventloop_cmd3} . "<\/td>";
    $re .= "<\/tr>";

    $re .= "<tr>";
    $re .= "<td>{Event_LOOP} Verteilt auf CMD4: <\/td>";
    $re .= "<td>&nbsp;&nbsp;&nbsp;<\/td>";
    $re .= "<td> " . $hash->{helper}{statistics}{eventloop_cmd4} . "<\/td>";
    $re .= "<\/tr>";

    $re .= "<tr>";
    $re .= "<td>{Event_LOOP} Verteilt auf Bridge: <\/td>";
    $re .= "<td>&nbsp;&nbsp;&nbsp;<\/td>";
    $re .= "<td> " . $hash->{helper}{statistics}{eventloop_bridge} . "<\/td>";
    $re .= "<\/tr>";

    $re .= "<tr>";
    $re .= "<td>{Event_LOOP} nicht genutzt : <\/td>";
    $re .= "<td>&nbsp;&nbsp;&nbsp;<\/td>";
    $re .= "<td> " . $hash->{helper}{statistics}{eventignored} . "<\/td>";
    $re .= "<\/tr>";

    $re .= "<tr>";
    $re .= "<td>{Event_LOOP} ungenutzte Events :<\/td>";
    $re .= "<td>&nbsp;&nbsp;&nbsp;<\/td>";
    $re .= "<td><select style=\"disabled\" >" . $unused . "\/<select><\/td>";
    $re .= "<\/tr>";
    $re .= "<\/table>";
    return "<span style=\"font-size: medium\">" . $re . "<\/span>";
}

####################
sub MSwitch_AsyncOutput(@) {
    my ( $client_hash, $text ) = @_;
    asyncOutput( $client_hash, $text );
    return $text;
}

##################################
# schreibt log
sub MSwitch_Set_Writelog($@) {
    my ( $hash, $name, $cmd, @args ) = @_;
    my @logs = split( /\|/, $args[0] );
    shift @args;
    MSwitch_LOG($name,$logs[0],"@args");
    return;
}

# setze wizarddaten
sub MSwitch_Set_wizard($@) {
    my ( $hash, $name, $cmd, @args ) = @_;
    Log3( "test2", 5, "args: @args - " . @args );
    FW_directNotify( "FILTER=$name", "#FHEMWEB:WEB", "setargument('$args[0]')",
        "" );
    return;
}

sub MSwitch_Set_alert($@) {
    my ( $hash, $name, $cmd, @args ) = @_;
    my $client_hash = $hash->{CL};
    my $ret = asyncOutput( $hash->{CL}, "test " . $hash->{CL} . " test" );
    return;
}

# setze wizarddaten
sub MSwitch_Set_wizard1($@) {
    my ( $hash, $name, $cmd, @args ) = @_;
    FW_directNotify(
        "FILTER=$name",                        "#FHEMWEB:WEB",
        "setargument('$args[0]', '$args[1]')", ""
    );
    return;
}

##################################
#timer on/off
sub MSwitch_Set_timer($@) {
    my ( $hash, $name, $cmd, @args ) = @_;
	my $showevents = MSwitch_checkselectedevent( $hash, "timer" );
    readingsSingleUpdate( $hash, "timer", $args[0], $showevents );
    if ( $args[0] eq "on" ) {
        MSwitch_Clear_timer($hash);
        MSwitch_Createtimer($hash);
    }
    if ( $args[0] eq "off" ) {
        MSwitch_Clear_timer($hash);
    }
    return;
}

##################################

sub MSwitch_Set_ResetCmdCount($@) {
    my ( $hash, $name, $cmd, @args ) = @_;
	my $showevents;
    if ( $args[0] eq "1" ) {
		$showevents = MSwitch_checkselectedevent( $hash, "EVT_CMD1_COUNT" );
        readingsSingleUpdate( $hash, "EVT_CMD1_COUNT", 0, $showevents );
    }
    if ( $args[0] eq "2" ) {
		$showevents = MSwitch_checkselectedevent( $hash, "EVT_CMD2_COUNT" );
        readingsSingleUpdate( $hash, "EVT_CMD2_COUNT", 0, $showevents );
    }
    if ( $args[0] eq "all" ) {
		$showevents = MSwitch_checkselectedevent( $hash, "EVT_CMD1_COUNT" );
        readingsSingleUpdate( $hash, "EVT_CMD1_COUNT", 0, $showevents );
		$showevents = MSwitch_checkselectedevent( $hash, "EVT_CMD2_COUNT" );
        readingsSingleUpdate( $hash, "EVT_CMD2_COUNT", 0, $showevents );
    }
    return;
}

##################################

sub MSwitch_Set_ReloadTimer($@) {
    my ( $hash, $name, $cmd, @args ) = @_;
    MSwitch_Clear_timer($hash);
    MSwitch_Createtimer($hash);
    return;
}

##################################

sub MSwitch_Set_Wizard($@) {
    my ( $hash, $name, $cmd, @args ) = @_;
    $hash->{helper}{mode}      = 'absorb';
    $hash->{helper}{modesince} = time;
    return;
}

##################################

sub MSwitch_Set_Freesearch($@) {
    my ( $hash, $name, $cmd, @args ) = @_;
   
    my $searchstring      = $args[0];
	my $orgsearch = $args[0];
my @found_devices = devspec2array("TYPE=MSwitch:FILTER=.msconfig=1");

($searchstring) =~ s/(.|\n)/sprintf("%02lx ", ord $1)/eg;
$searchstring =~ s/ //g;

my $oldconf = MSwitch_backup_this( $hash, 'rename' );
my $result = "nothing found";
my $raw ="";
if ( $oldconf =~ m/$searchstring/ ) {

FW_directNotify(
					"FILTER=$found_devices[0]",
					"#FHEMWEB:WEB",
					"searchinformation('$name')",
					""
				);		
				
				
			 FW_directNotify(
            "FILTER=$found_devices[0]",
            "#FHEMWEB:WEB",
            "information('Suchtext gefunden im Device: $name ')",
            ""
        );		
				
	$raw = MSwitch_Asc($oldconf);
	my $backupdatei = $raw;
    my @found = split( /\n/, $backupdatei );
	
	for (@found) 
	{
		$raw= $_;
			
		if ( $raw =~ m/$orgsearch/ )
		{
			
			
				if ( $raw =~ m/#N -> (.*)/ )   
				{	
				$result = "found";
				#    #N -> Aussenlicht_manuell_1
				 FW_directNotify(
					"FILTER=$found_devices[0]",
					"#FHEMWEB:WEB",
					"information('   -> Suchtext im Namen gefunden: $1 ')",
					""
				);	
				next;
				}
						
				if ( $raw =~ m/#S .Trigger_device -> (.*)/ )   
				{	
				$result = "found";
				 FW_directNotify(
					"FILTER=$found_devices[0]",
					"#FHEMWEB:WEB",
					"information('   -> Suchtext im Trigger gefunden: $name ')",
					""
				);	
				next;
				}
				
				if ( $raw =~ m/#S .Device_Affected -> (.*)/ )   
				{	
				$result = "found";
				 FW_directNotify(
					"FILTER=$found_devices[0]",
					"#FHEMWEB:WEB",
					"information('   -> Suchtext in den CMDs gefunden ( Befehlsausführung ) ')",
					""
				);	
				next;
				}
				
				
				if ( $raw =~ m/#S .Device_Affected_Details_new -> (.*)/ )   
				{	
				$raw =~ s/$orgsearch-AbsCmd//g;
				
				if ( $raw =~ m/$orgsearch/ )
				{
					 $result = "found";
						  FW_directNotify(
							 "FILTER=$found_devices[0]",
							 "#FHEMWEB:WEB",
							 "information('   -> Suchtext in den Conditions gefunden ( Bedingungen ) ')",
							 ""
						 );	
						 next;
				}
	
				}
				

				if ( $raw =~ m/#A MSwitch_Device_Groups -> (.*)/ )   
				{	
				$result = "found";
				 FW_directNotify(
					"FILTER=$found_devices[0]",
					"#FHEMWEB:WEB",
					"information('   -> Suchtext in einer Gruppendefinition gefunden ')",
					""
				);	
				next;
				}
				
		next;
		}
	}
	
}

  if (( @found_devices > 0 ) && ($result eq "found" )){
         FW_directNotify(
             "FILTER=$found_devices[0]",
             "#FHEMWEB:WEB",
             "information('____________________________________________\\n')",
             ""
         );
     }

return ;

}

sub MSwitch_Set_ChangeRenamed($@) {
    my ( $hash, $name, $cmd, @args ) = @_;
    my $changestring = $args[0] . "#" . $args[1];
    my $oldname      = $args[0];
    my $newname      = $args[1];
	
	my @found_devices = devspec2array("TYPE=MSwitch:FILTER=.msconfig=1");
	
	return if $found_devices[0] eq $name;
	
    ($oldname) =~ s/(.|\n)/sprintf("%02lx ", ord $1)/eg;
    $oldname =~ s/ //g;
	
	
    ($newname) =~ s/(.|\n)/sprintf("%02lx ", ord $1)/eg;
    $newname =~ s/ //g;
	
    my $oldconf = MSwitch_backup_this( $hash, 'rename' );
    $oldconf =~ s/$oldname/$newname/g;
    $data{MSwitch}{$name}{backupdatei} = $oldconf;

    MSwitch_restore_this( $hash, 'configfile' );
	
   if ( @found_devices > 0 ) {
        FW_directNotify(
            "FILTER=$found_devices[0]",
            "#FHEMWEB:WEB",
            "information('Device $name angepasst')",
            ""
        );
    }
    return;
}

##################################

sub MSwitch_Set_ExecCmd($@) {
    my ( $hash, $name, $cmd, @args ) = @_;
    my $comand;
    my $execids = "0";
    $comand = "on"  if $cmd eq 'exec_cmd_1';
    $comand = "off" if $cmd eq 'exec_cmd_2';

    $data{MSwitch}{$name}{setdata}{last_cmd}    = "cmd_1" if $comand eq "on";
    $data{MSwitch}{$name}{setdata}{last_cmd}    = "cmd_2" if $comand eq "off";

    if ( !defined $args[0] ) { $args[0] = ""; }

    if ( $args[0] eq 'ID' ) {
        $execids = $args[1];
        $args[0] = 'ID';
    }
	
	
	
	
    if ( $args[0] eq "" ) {
         MSwitch_LOG( $name, 6,"### Aufruf SUB_Exec_Notif mit event : --- ". __LINE__ );
        MSwitch_Exec_Notif( $hash, $comand, 'nocheck', '', 0 );
        return;
    }
    if ( $args[0] ne 'ID' || $args[0] ne '' ) {
		 $hash->{helper}{argbridge} =  $args[2];
		
        if ( $args[1] !~ m/\d/ ) {
            return;
        }
    }

 if ( defined $args[2] ) { 


   $hash->{helper}{argbridge} =  $args[2];


 MSwitch_LOG( $name, 6,"übergebenes argument gefunden $args[2] L:" . __LINE__ );
 }

    # cmd1 abarbeiten
    MSwitch_LOG( $name, 6,"ausführung exec_cmd_1 $args[1] L:" . __LINE__ );
    MSwitch_LOG( $name, 6,"### Aufruf SUB_Exec_Notif mit event :--- ". __LINE__ );
	MSwitch_LOG( $name, 6,"### Aufruf SUB_Exec_Notif mit ID : $execids ". __LINE__ );
	
    MSwitch_Exec_Notif( $hash, $comand, 'nocheck', '', $execids );
    return;
}

##################################

sub MSwitch_Set_AddEvent($@) {
    my ( $hash, $name, $cmd, @args ) = @_;
    MSwitch_Make_Undo($hash);

    delete $hash->{helper}{config};

    # event manuell zufügen
    my $devName = ReadingsVal( $name, '.Trigger_device', '' );
    $args[0] =~ s/\[sp\]/ /g;
    my @newevents = split( /,/, $args[0] );
    if ( ReadingsVal( $name, '.Trigger_device', '' ) eq "all_events" ) {
        for (@newevents) {
            $hash->{helper}{events}{all_events}{$_} = "on";
        }
    }
    else {
        for (@newevents) {
            $hash->{helper}{events}{$devName}{$_} = "on";
        }
    }
    my $events    = '';
    my $eventhash = $hash->{helper}{events}{$devName};
    for my $name ( keys %$eventhash ) {
        $events .= $name . '#[tr]';
    }
    chop($events);
    chop($events);
    chop($events);
    chop($events);
    chop($events);

    readingsSingleUpdate( $hash, ".Device_Events", $events, 0 );
    return;
}

##################################
sub MSwitch_Set_DelRepeats($@) {
    my ( $hash, $name, $cmd, @args ) = @_;
    MSwitch_DeleteRepeats($hash);
    return;
}

##################################
sub MSwitch_Set_DelDelays($@) {
    my ( $hash, $name, $cmd, @args ) = @_;
	
	
	MSwitch_LOG( $name, 6, "-> args !!! -" . ($args[0] // '') . "-   L:" . __LINE__ );
	
	
    if ( !defined $args[0] || $args[0] eq "" ) {
		
		MSwitch_LOG( $name, 6, "-> Jump delete   L:" . __LINE__ );
		
		
        #MSwitch_Delete_Delay( $hash, $name,"all" );
		MSwitch_Delete_Delay( $hash,"all" );
    }
    else {
		MSwitch_LOG( $name, 6, "-> Jump delete specific   L:" . __LINE__ );
        MSwitch_Delete_specific_Delay( $hash, $name, $args[0] );
    }
    return;
}

##################################
sub MSwitch_Set_DelHistory($@) {
    my ( $hash, $name, $cmd, @args ) = @_;
    fhem("deletereading $name .*_h.*");
    delete $hash->{helper}{eventhistory};
    delete $hash->{helper}{eventhistory};
    return;
}

##################################
sub MSwitch_Set_switching_once($@) {
    my ( $hash, $name, $cmd, @args ) = @_;
    delete $hash->{helper}{lastexecute};
    return;
}
################################
#logging web.js
sub MSwitch_Set_loggingwebjs($@) {
    my ( $hash, @args ) = @_;
    if ( defined $args[0] && $args[0] eq "1" ) {
        $hash->{helper}{aktivelog} = "on";
    }
    else {
        delete $hash->{helper}{aktivelog};
    }
    return;
}

################################
sub MSwitch_Set_ResetDevice($@) {
    my ( $hash, $name, $cmd, @args ) = @_;
    if ( $args[0] eq 'checked' )
	{
        $hash->{helper}{config} = "no_config";
        my $testreading = $hash->{READINGS};
        delete $hash->{DEF};
		
        MSwitch_Delete_Delay( $hash, $name );
        MSwitch_DeleteRepeats($hash);
        delete $data{MSwitch}{devicecmds1}{$name};
        delete $data{MSwitch}{last_devicecmd_save};
        delete $hash->{helper}{eventhistory};
       # delete( $hash->{MSwitch_IncommingHandle} );
        delete $hash->{helper}{eventtoid};
        delete $hash->{helper}{savemodeblock};
        delete $hash->{helper}{sequenz};
        delete $hash->{helper}{history};
        delete $hash->{helper}{eventlog};
        delete $hash->{helper}{mode};
        delete $hash->{helper}{reset};
        delete $hash->{READINGS};

        my %keys;
        for my $attrdevice ( keys %{ $attr{$name} } )    #geht
        {
            fhem "deleteattr $name $attrdevice";
        }

		$hash->{MSwitch_Modulversion}         = $version;
        $hash->{MSwitch_Datenstruktur} = $vupdate;
        $hash->{MSwitch_Autoupdate}    = $autoupdate;
        $hash->{MODEL}                 = $startmode . " " . $version;
		

        readingsBeginUpdate($hash);
        readingsBulkUpdate( $hash, ".Device_Events",   "no_trigger", 0 );
        readingsBulkUpdate( $hash, ".Trigger_cmd_off", "no_trigger", 0 );
        readingsBulkUpdate( $hash, ".Trigger_cmd_on",  "no_trigger", 0 );
        readingsBulkUpdate( $hash, ".Trigger_off",     "no_trigger", 0 );
        readingsBulkUpdate( $hash, ".Trigger_on",      "no_trigger", 0 );
        readingsBulkUpdate( $hash, ".Trigger_device",  "no_trigger", 0 );
        readingsBulkUpdate( $hash, ".Trigger_log",     "off",        0 );
        readingsBulkUpdate( $hash, "state",            "active",    0 );
        readingsBulkUpdate( $hash, ".V_Check",         $vupdate,     0 );
        readingsBulkUpdate( $hash, ".First_init",      'done' );
        readingsEndUpdate( $hash, 0 );

        setDevAttrList( $name, $attrresetlist );
        $hash->{NOTIFYDEV}                        = 'no_trigger';
        $attr{$name}{MSwitch_Eventhistory}        = '0';
        $attr{$name}{MSwitch_Safemode}            = $startsafemode;
        $attr{$name}{MSwitch_Help}                = '0';
        $attr{$name}{MSwitch_Debug}               = '0';
        $attr{$name}{MSwitch_Expert}              = '0';
        $attr{$name}{MSwitch_Delete_Delays}       = '1';
        $attr{$name}{MSwitch_Include_Devicecmds}  = '1';
        $attr{$name}{MSwitch_Include_Webcmds}     = '0';
        $attr{$name}{MSwitch_Include_MSwitchcmds} = '0';
        $attr{$name}{MSwitch_Extensions}          = '0';
        $attr{$name}{MSwitch_Mode}                = $startmode;
        $attr{$name}{MSwitch_Ignore_Types} = join( " ", @doignore );
        return;
    }
    my $client_hash = $hash->{CL};
    $hash->{helper}{tmp}{reset} = "on";
	MSwitch_assoziation($hash);
    return;
}

################################
sub MSwitch_Set_SetTrigger($@) {
    my ( $hash, $name, $cmd, $trig ) = @_;
	my @args = split (/ /,MSwitch_Asc($trig));
	if ( $args[6] eq 'NoCondition' ) { $args[6] = ""; }
	$args[6]=MSwitch_Hex($args[6]);

    MSwitch_Make_Undo($hash);

    MSwitch_Clear_timer($hash);
    delete $hash->{helper}{config};
    delete $hash->{helper}{wrongtimespeccond};
	
	readingsSingleUpdate( $hash, ".Trigger_device", $args[0], 0 );
    my $oldtrigger = ReadingsVal( $name, '.Trigger_device', '' );

    MSwitch_LOG( $name, 6,"settrigger".__LINE__);
	readingsBeginUpdate($hash);
    readingsBulkUpdate( $hash, ".Trigger_condition", $args[6], 0 );
    readingsBulkUpdate( $hash, ".Trigger_time_1",    '',       0 );
    readingsBulkUpdate( $hash, ".Trigger_time_2",    '',       0 );
    readingsBulkUpdate( $hash, ".Trigger_time_3",    '',       0 );
    readingsBulkUpdate( $hash, ".Trigger_time_4",    '',       0 );
    readingsBulkUpdate( $hash, ".Trigger_time_5",    '',       0 );
	readingsEndUpdate( $hash, 0 );
	
	readingsBeginUpdate($hash);
    if ( defined $args[1] && $args[1] ne 'NoTimer' ) {
        readingsBulkUpdate( $hash, ".Trigger_time_1", $args[1], 0 );
    }
    if ( defined $args[2] && $args[2] ne 'NoTimer' ) {
        readingsBulkUpdate( $hash, ".Trigger_time_2", $args[2], 0 );
    }
    if ( defined $args[3] && $args[3] ne 'NoTimer' ) {
        readingsBulkUpdate( $hash, ".Trigger_time_3", $args[3], 0 );
    }
    if ( defined $args[4] && $args[4] ne 'NoTimer' ) {
        readingsBulkUpdate( $hash, ".Trigger_time_4", $args[4], 0 );
    }
    if ( defined $args[5] && $args[5] ne 'NoTimer' ) {
        readingsBulkUpdate( $hash, ".Trigger_time_5", $args[5], 0 );
    }

	readingsEndUpdate( $hash, 0 );
    MSwitch_Createtimer($hash);

    if ( !defined $args[7] ) {
        readingsDelete( $hash, '.Trigger_Whitelist' );
    }
    else {

        MSwitch_LOG( $name, 6,"Whitelist :   $args[7]".__LINE__);
        readingsSingleUpdate( $hash, ".Trigger_Whitelist", $args[7], 0 );
    }

    if ( $oldtrigger ne $args[0] ) {
        MSwitch_Delete_Triggermemory($hash);    # lösche alle events
    }

    $hash->{helper}{events}{ $args[0] }{'no_trigger'} = "on";
    if ( $args[0] ne 'no_trigger' ) 
	{
        if ( $args[0] eq "all_events" ) 
		{
            delete $hash->{NOTIFYDEV};
            if ( ReadingsVal( $name, '.Trigger_Whitelist', '' ) ne '' ) {
                my $argument = ReadingsVal( $name, '.Trigger_Whitelist', '' );
				my $resc=0;
				$argument =~ s/\$SELF/$name/g;
               while ( $argument =~ m/\[(.*)\:(.*)\]/ ) {
				   $resc++;
				   last if $resc > 10;
                    MSwitch_LOG( $name, 6," -- $resc -- Whitelist :   found setmagic".__LINE__);
                    $argument = MSwitch_check_setmagic_i( $hash, $argument );
                    MSwitch_LOG( $name, 6,"Whitelist :   new -> $argument".__LINE__);
                }

                $hash->{NOTIFYDEV} = $argument;
            }
        }
        else 
		{

            if ( $args[0] ne "MSwitch_Self" ) 
			{
                $hash->{NOTIFYDEV} = $args[0];
            }
            else 
			{
                $hash->{NOTIFYDEV} = $name;
            }
        }
    }
    else 
	{
        $hash->{NOTIFYDEV} = 'no_trigger';
    }
	my $showevents = MSwitch_checkselectedevent( $hash, "EVENT" );
	
	MSwitch_assoziation($hash);
    readingsSingleUpdate( $hash, "EVENT", "init", $showevents );
	delete $data{MSwitch}{$name}{TCond};
    return;
}

###############################

sub MSwitch_Set_SetTrigger1($@) {
    my ( $hash, $name, $cmd, @args ) = @_;
    MSwitch_Make_Undo($hash);

    delete $hash->{helper}{config};

    # setze trigger events
    my $triggeron     = '';
    my $triggeroff    = '';
    my $triggercmdon  = '';
    my $triggercmdoff = '';
    $args[0] =~ s/~/ /g;
    $args[1] =~ s/~/ /g;
    $args[2] =~ s/~/ /g;
    $args[3] =~ s/~/ /g;
    $args[4] =~ s/~/ /g;
    if ( !defined $args[1] ) { $args[1] = "" }
    if ( !defined $args[3] ) { $args[3] = "" }
    $triggeron  = $args[0];
    $triggeroff = $args[1];
    if ( !defined $args[3] ) { $args[3] = "" }
    if ( !defined $args[4] ) { $args[4] = "" }
    $triggercmdon  = $args[3];
    $triggercmdoff = $args[4];
    readingsBeginUpdate($hash);
    readingsBulkUpdate( $hash, ".Trigger_on",      $triggeron ,0);
    readingsBulkUpdate( $hash, ".Trigger_off",     $triggeroff ,0);
    readingsBulkUpdate( $hash, ".Trigger_cmd_on",  $triggercmdon,0 );
    readingsBulkUpdate( $hash, ".Trigger_cmd_off", $triggercmdoff,0 );
    readingsEndUpdate( $hash, 0 );
	delete $data{MSwitch}{$name}{TCond};
    return if $hash->{MSwitch_Init} ne 'define';
	fhem( "modify $name " );
	MSwitch_assoziation($hash);
    return;
}

################################
sub MSwitch_Set_OnOff($@) {
    my ( $ic, $showevents, $devicemode, $delaymode, $hash, $name, $cmd, @args )
      = @_;
    my $oldstate = ReadingsVal( $name, "state", 'undef' );

    my $event = $hash->{helper}{aktevent};
	$showevents = AttrVal( $name, "MSwitch_generate_Events", 0 );
  my $attrrandomnumber = AttrVal( $name, 'MSwitch_RandomNumber', '' );
if ( $attrrandomnumber ne '' ) {
        MSwitch_Createnumber($hash);
    }



    # test wait attribut
    if ( ReadingsVal( $name, "waiting", '0' ) > time ) {
        # teste auf attr waiting verlesse wenn gesetzt
        return "";
    }
    else {
        # reading löschen
        delete $hash->{READINGS}{waiting};
        $data{MSwitch}{$name}{setdata}{last_ID}     = "match";
        $data{MSwitch}{$name}{setdata}{last_cmd}    = "cmd_1" if $cmd eq "on";
        $data{MSwitch}{$name}{setdata}{last_cmd}    = "cmd_2" if $cmd eq "off";
        $data{MSwitch}{$name}{setdata}{last_switch} = "on" if $cmd eq "on";
        $data{MSwitch}{$name}{setdata}{last_switch} = "off" if $cmd eq "off";
    }
	$showevents = MSwitch_checkselectedevent( $hash, "state" );
    readingsSingleUpdate( $hash, "state", $cmd, $showevents );

############################

    MSwitch_Safemode($hash);

    delete $hash->{helper}{evtparts};
    delete $hash->{helper}{evtparts}{event};
    delete $hash->{helper}{aktevent};

    MSwitch_Readings( $hash, $name );
    if ( $devicemode eq "Dummy"
        && AttrVal( $name, "MSwitch_Selftrigger_always", 0 ) == 0 )
    {
		delete $hash->{helper}{deepsave};
        MSwitch_setdata( $hash, $name );
        return;
    }

    #deeprecsave
    $hash->{helper}{deepsave} = $cmd;
	MSwitch_Set_Statecounter( $name, $oldstate, $cmd );
    MSwitch_Exec_Notif( $hash, $cmd, 'nocheck', $event, 0 );

    delete $hash->{helper}{deepsave};
    MSwitch_setdata( $hash, $name );
    
	if (($cmd eq "on" && $oldstate eq "off" )||( $cmd eq "off" && $oldstate eq "off"))
    {
	if (AttrVal( $name, "MSwitch_Mode", "Notify" ) ne "Notify" && AttrVal( $name, "MSwitch_State_Counter", "off" ) eq "after_switch"){

	$showevents=1;
	$showevents = MSwitch_checkselectedevent( $hash, "off_time" );
    readingsSingleUpdate( $hash, "off_time", 0, $showevents );
	$showevents = MSwitch_checkselectedevent( $hash, "on_time" );
	readingsSingleUpdate( $hash, "on_time", 0, $showevents );
	}
	}
    return;
}

##############################

sub MSwitch_Set_Statecounter($@) {
    my ( $name, $oldstate, $cmd ) = @_;
    my $hash = $defs{$name};

    if (   AttrVal( $name, "MSwitch_State_Counter", "off" ) eq "off"
        || AttrVal( $name, "MSwitch_Mode", "Notify" ) eq "Notify" )
    {
        return;
    }
    my $showevents = AttrVal( $name, "MSwitch_generate_Events", 0 );

    # MSwitch_Mode

    if (   ( $cmd eq "on" && $oldstate eq "off" )
        || ( $cmd eq "off" && $oldstate eq "off" ) )
    {

        my $oldofftime = ReadingsVal( $name, "off_time",           0 );
        my $lastswitch = ReadingsVal( $name, "last_ON_OFF_switch", time );
        my $newofftime = $oldofftime + ( time - $lastswitch );
		$showevents = MSwitch_checkselectedevent( $hash, "off_time" );
        readingsSingleUpdate( $hash, "off_time", int $newofftime, $showevents );
    }

    if ( $cmd eq "on" ) {
        my $oncount = ReadingsVal( $name, "on_count", 0 );
        $oncount++;
		$showevents = MSwitch_checkselectedevent( $hash, "on_count" );
        readingsSingleUpdate( $hash, "on_count", $oncount, $showevents );

    }

    if ( $cmd eq "off" ) {
        my $offcount = ReadingsVal( $name, "off_count", 0 );
        $offcount++;
		$showevents = MSwitch_checkselectedevent( $hash, "off_count" );
        readingsSingleUpdate( $hash, "off_count", $offcount, $showevents );
    }

    if (   ( $cmd eq "off" && $oldstate eq "on" )
        || ( $cmd eq "on" && $oldstate eq "on" ) )
    {

        my $oldontime  = ReadingsVal( $name, "on_time",            0 );
        my $lastswitch = ReadingsVal( $name, "last_ON_OFF_switch", time );
        my $newontime = $oldontime + ( time - $lastswitch );
		$showevents = MSwitch_checkselectedevent( $hash, "on_time" );
        readingsSingleUpdate( $hash, "on_time", int $newontime, $showevents );
    }
	$showevents = MSwitch_checkselectedevent( $hash, "last_ON_OFF_switch" );
    readingsSingleUpdate( $hash, "last_ON_OFF_switch", int time, $showevents );
    return;
}

################################

sub MSwitch_Set_Devices($@) {
    my ( $hash, $name, $cmd, @args ) = @_;
    MSwitch_Make_Undo($hash);

    delete $hash->{helper}{config};

    # setze devices
    my $devices = $args[0];
    if ( $devices eq 'null' ) {
        readingsSingleUpdate( $hash, ".Device_Affected", 'no_device', 0 );
        return;
    }
    my @olddevices =
      split( /,/, ReadingsVal( $name, '.Device_Affected', 'no_device' ) );
    my @devices = split( /,/, $args[0] );
    my $addolddevice = '';
    for (@devices) {
        my $testdev = $_;
      LOOP6: for my $olddev (@olddevices) {
            my $oldcmd  = '';
            my $oldname = '';
            ( $oldname, $oldcmd ) = split( /-AbsCmd/, $olddev );
            if ( !defined $oldcmd ) { $oldcmd = '' }
            if ( $oldcmd eq '1' )   { next LOOP6 }
            if ( $oldname eq $testdev ) {
                $addolddevice .= $olddev . ',';
            }
        }
        $_ .= '-AbsCmd1';
    }
    chop($addolddevice);
    $devices = join( ',', @devices ) . ',' . $addolddevice;
    my @sortdevices = split( /,/, $devices );
    @sortdevices = sort @sortdevices;
    $devices = join( ',', @sortdevices );
    readingsSingleUpdate( $hash, ".Device_Affected", $devices, 0 );
    MSwitch_Set_DetailsBlanko( $hash, $name );
	MSwitch_assoziation($hash);
    return;
}
###############################
sub MSwitch_Set_DetailsBlanko($$) {
    my $blankoinhalt =
"no_action#[NF]no_action#[NF]#[NF]#[NF]delay0#[NF]delay0#[NF]#[NF]#[NF]#[NF]#[NF]#[NF]#[NF]1#[NF]0#[NF]#[NF]0#[NF]0#[NF]1#[NF]0#[NF]0";
    my ( $hash, $name ) = @_;
    my @devices = split( /,/, ReadingsVal( $name, '.Device_Affected', '' ) );
	
	my @bestand = MSwitch_Load_Details($hash);
	
	my %bestandshash;
    for my $bestandsdevice (@bestand) {
        my @bestandsparts = split( /#\[NF\]/, $bestandsdevice, 2 );
        $bestandshash{ $bestandsparts[0] } = $bestandsparts[1];
    }
    my $inhalt;
    my @newdevices;
    for my $bestandsdevice (@devices) {
        my $newdevice;
        $inhalt = $bestandshash{$bestandsdevice};
        if ( !defined $inhalt || $inhalt eq "" ) {
            $bestandshash{$bestandsdevice} = $blankoinhalt;
            $newdevice = $bestandsdevice . "#[NF]" . $blankoinhalt;
        }
        else {
            $newdevice = $bestandsdevice . "#[NF]" . $inhalt;
        }
        push( @newdevices, $newdevice );
    }
    my $finalfile = join( "#[ND]", @newdevices );
	
	delete $data{MSwitch}{$name}{Device_Affected_Details};
	delete $data{MSwitch}{$name}{TCond};
	MSwitch_Save_Details($hash,$finalfile);

    return;
}
################################

sub MSwitch_Set_Detailsraw($@) {
    my ( $hash, $name, $cmd, @args ) = @_;
	
	
	MSwitch_LOG( "test", 0,"startraw 1" );
	
	$args[0] = urlDecode($args[0]);
	$args[0] = MSwitch_Hex($args[0]);
	MSwitch_Set_Details( $hash, $name, $cmd, @args );
	MSwitch_LOG( "test", 0,"rawende 1" );
	return;
}

################################

sub MSwitch_Set_Details($@) {
    my ( $hash, $name, $cmd, @args ) = @_;
    MSwitch_Make_Undo($hash);

    delete $hash->{helper}{config};

    # setze devices details
	$args[0] = MSwitch_Asc($args[0]);

    #deviceasch
    my %devhash = split( /#\[DN\]/, $args[0] );
    my @devices = split( /,/, ReadingsVal( $name, '.Device_Affected', '' ) );
    my @inputcmds   = split( /#\[ND\]/, $args[0] );
    my $error       = '';
    my $key         = '';
    my $savedetails = '';
    my $devicecmd   = '';
  LOOP10: for (@devices) {
        my @devicecmds = split( /#\[NF\]/, $devhash{$_} );
        if ( $_ eq "FreeCmd-AbsCmd1" ) {
            $devicecmd = $devicecmds[2];
        }
        $savedetails .= $_ . '#[NF]';
        $savedetails .= $devicecmds[0] . '#[NF]';
        $savedetails .= $devicecmds[1] . '#[NF]';
        $savedetails .= $devicecmds[2] . '#[NF]';
        $savedetails .= $devicecmds[3] . '#[NF]';
        $savedetails .= $devicecmds[4] . '#[NF]';
        $savedetails .= $devicecmds[5] . '#[NF]';
        $savedetails .= $devicecmds[7] . '#[NF]';
        $savedetails .= $devicecmds[6] . '#[NF]';

        if ( defined $devicecmds[8] ) {
            $savedetails .= $devicecmds[8] . '#[NF]';
        }
        else {
            $savedetails .= '' . '#[NF]';
        }

        if ( defined $devicecmds[9] ) {
            $savedetails .= $devicecmds[9] . '#[NF]';
        }
        else {
            $savedetails .= '' . '#[NF]';
        }

        if ( defined $devicecmds[10] ) {
            $savedetails .= $devicecmds[10] . '#[NF]';
        }
        else {
            $savedetails .= '' . '#[NF]';
        }

        if ( defined $devicecmds[11] ) {
            $savedetails .= $devicecmds[11] . '#[NF]';
        }
        else {
            $savedetails .= '' . '#[NF]';
        }

        # priority
        if ( defined $devicecmds[12] && $devicecmds[12] ne 'undefined' ) {
            $savedetails .= $devicecmds[12] . '#[NF]';
        }
        else {
            $savedetails .= '1' . '#[NF]';
        }

        # id
        if ( defined $devicecmds[13] && $devicecmds[13] ne 'undefined' ) {
            $savedetails .= $devicecmds[13] . '#[NF]';
        }
        else {
            $savedetails .= '0' . '#[NF]';
        }

        # comment
        if ( defined $devicecmds[14] && $devicecmds[14] ne 'undefined' ) {
            $savedetails .= $devicecmds[14] . '#[NF]';
        }
        else {
            $savedetails .= '' . '#[NF]';
        }

        # exit1
        if ( defined $devicecmds[15] && $devicecmds[15] ne 'undefined' ) {
            $savedetails .= $devicecmds[15] . '#[NF]';
        }
        else {
            $savedetails .= '0' . '#[NF]';
        }

        # exit2
        if ( defined $devicecmds[16] && $devicecmds[16] ne 'undefined' ) {
            $savedetails .= $devicecmds[16] . '#[NF]';
        }
        else {
            $savedetails .= '0' . '#[NF]';
        }

        # show
        if ( defined $devicecmds[17] && $devicecmds[17] ne 'undefined' ) {
            $savedetails .= $devicecmds[17] . '#[NF]';
        }
        else {
            $savedetails .= '1' . '#[NF]';
        }

        # show
        if ( defined $devicecmds[18] && $devicecmds[18] ne 'undefined' ) {
            $savedetails .= $devicecmds[18] . '#[NF]';
        }
        else {
            $savedetails .= '0' . '#[NF]';
        }

        #repeatcondition
        if ( defined $devicecmds[19] && $devicecmds[19] ne 'undefined' ) {
            $savedetails .= $devicecmds[19] . '#[NF]';
        }
        else {
            $savedetails .= '0' . '#[NF]';
        }

        ### identifier
        if ( defined $devicecmds[20] && $devicecmds[20] ne '' ) {
            $savedetails .= $devicecmds[20] . '#[NF]';
        }
        else {
            $savedetails .= '' . '#[NF]';
        }

        if ( defined $devicecmds[21] && $devicecmds[21] ne '' ) {
            $savedetails .= $devicecmds[21] . '#[ND]';
        }
        else {
            $savedetails .= '' . '#[ND]';
        }

    }
    chop($savedetails);
    chop($savedetails);
    chop($savedetails);
    chop($savedetails);
    chop($savedetails);

    # ersetzung sonderzeichen etc mscode
    # auskommentierte wurden bereits dur jscript ersetzt

    $savedetails =~ s/\n/#[nl]/g;

	delete $data{MSwitch}{$name}{Device_Affected_Details};
	delete $data{MSwitch}{$name}{TCond};
	MSwitch_Save_Details($hash,$savedetails);
	
	MSwitch_assoziation($hash);

    return if $hash->{MSwitch_Init} ne 'define';
    my $definition = $hash->{DEF};
	fhem( "modify $name " );
	MSwitch_assoziation($hash);
    return;
}

################################

sub MSwitch_CreateSet($$$) {

    my ( $hash, $name, $typ ) = @_;

    my %select;
    my @selectline;
    if ( $typ eq "Notify" ) {
        %select = %setsnotify;
    }

    if ( $typ eq "Toggle" ) {
        %select = %setstoggle;
    }

    if ( $typ eq "Full" ) {
        %select = %setsfull;
    }

    if ( $typ eq "Dummy" ) {
        if ( AttrVal( $name, "MSwitch_Selftrigger_always", 0 ) > 0 ) {
            %select = %setsdummywithst;
        }
        else {
            %select = %setsdummywithoutst;
        }
    }

    for my $key ( sort keys %select ) {

        my $opts;
        $opts = $select{$key} if ( exists( $select{$key} ) );
        push( @selectline, $key . ':' . $opts );
    }

    return ( "@selectline", %select );
}

################################
sub MSwitch_Set($@) {
    my ( $hash, $name, $cmd, @args ) = @_;
    if (defined $cmd && $cmd eq 'refreshConfig' && $name eq 'MSwitch_Config') {
        return "Kein MSwitch-Config-Service" unless ReadingsVal($name,'.msconfig',0) eq '1';
        return MSwitch_InstallService($hash,$args[0]) if @args == 1 && $args[0] =~ /\A[0-9]{10}\z/;
        return "Verwendung: set MSwitch_Config refreshConfig" if @args;
        return MSwitch_RefreshConfig('manual');
    }
    return "\"set $name\" needs at least one argument" unless defined $cmd;
    if ($cmd =~ /\A(?:configAttrStore|configAttrTransfer|configAttrDefaults|configAttrLoad)\z/) {
        return MSwitch_ConfigAttr_API($hash,$cmd,@args);
    }
    if ($cmd eq 'generatorImportApply') {
        return MSwitch_Generator_LocalizeError($name,MSwitch_Generator_Embedded_Apply($hash,@args));
    }
    if ($cmd eq 'generatorApply') {
        return MSwitch_Generator_LocalizeError($name, 'errGeneratorRequest') unless @args == 3;
        return MSwitch_Generator_LocalizeError($name, MSwitch_Generator_Apply($hash, @args));
    }
    my $dynlist   = "";
    my $special   = '';
    my $setwidget = "";

    return ""
    if ( IsDisabled($name) && ( $cmd eq 'on' || $cmd eq 'off' ) );    # Return without any further action if the module is disabled

    if ( $cmd ne "?" && $cmd ne "clearlog" && $cmd ne "writelog" ) {
        MSwitch_LOG( $name, 6,"\n ".localtime."\n---------- Moduleinstieg > SUB SET ----------\n- eingehender Setbefehl: $cmd \n- eingehende Argumente: @args   ");
    }

   my $ic = 'leer';

$ic = $hash->{helper}{trigwrite};


    # on/off übergabe mit parametern
my $showevents = MSwitch_checkselectedevent( $hash, "Parameter" );

		  if (   ( ( $cmd eq 'on' ) || ( $cmd eq 'off' ) )
        && ( defined $args[0] && $args[0] ne '' )
        && ( ($ic // '') ne 'notify' ) )
    {
		
        readingsSingleUpdate( $hash, "Parameter", $args[0], $showevents );
        $args[0] = "$name:" . $cmd . "_with_Parameter:$args[0]";
    }


 if ((( $cmd eq 'on' ) || ( $cmd eq 'off'  )) && ($hash->{helper}{trigwrite} // '') ne "noset"){



 



#from
 readingsSingleUpdate( $hash, "last_device_trigger", "OnOff" , $showevents ) ;
 }

    MSwitch_del_savedcmds($hash);    # prüfen lösche saveddevicecmd

    $hash->{MSwitch_Eventsave} = 'unsaved';

    $showevents = AttrVal( $name, "MSwitch_generate_Events", 0 );
    if ( AttrVal( $name, 'MSwitch_Debug', '0' ) ne "0" ) { $showevents = 1 }

    my $devicemode = AttrVal( $name, 'MSwitch_Mode',          'Notify' );
    my $delaymode  = AttrVal( $name, 'MSwitch_Delete_Delays', '0' );

    # randomnunner erzeugen wenn attr an
    if ( AttrVal( $name, 'MSwitch_RandomNumber', '' ) ne '' ) {
        MSwitch_Createnumber1($hash);
    }

#################################
    #Systembefehle
    ( my $setline, %sets ) = MSwitch_CreateSet( $hash, $name, $devicemode );

	if ( $cmd eq 'extractbackup' ) {
       my $ret = MSwitch_Set_extractbackup( $hash, $name, $cmd, @args );
        return $ret;
    }
	
	if ( $cmd eq 'deletefiles' ) {
       my $ret = MSwitch_Set_deletefiles( $hash, $name, $cmd, @args );
        return $ret;
    }
	
	if ( $cmd eq 'createconf' ) {
       my $ret = MSwitch_restore_this( $hash,"configdevice" );
        return $ret;
    }
	
	if ( $cmd eq 'extractbackup1' ) {
       my $ret = MSwitch_Set_extractbackup1( $hash, $name, $cmd, @args );
        return $ret;
    }

    if ( $cmd eq 'wizardcont' ) {
        MSwitch_Set_wizard( $hash, $name, $cmd, @args );
        return;
    }
    if ( $cmd eq 'alert' ) {
        MSwitch_Set_alert( $hash, $name, $cmd, @args );
        return;
    }
    if ( $cmd eq 'wizardcont1' ) {
        MSwitch_Set_wizard1( $hash, $name, $cmd, @args );
        return;
    }
    if ( $cmd eq 'writelog' ) {
        MSwitch_Set_Writelog( $hash, $name, $cmd, @args );
        return;
    }
    if ( $cmd eq 'timer' ) {
        MSwitch_Set_timer( $hash, $name, $cmd, @args );
        return;
    }
    if ( $cmd eq 'showgroup' ) {
        MSwitch_makegroupcmdout( $hash, $args[0] );
        return;
    }
    if ( $cmd eq 'undo' ) {
        return "Undo is disabled" unless MSwitch_UndoEnabled();
        return "No recent undo backup available" unless MSwitch_UndoAvailable($hash);
        MSwitch_restore_this( $hash, "undo" );
        return;
    }

    if ( $cmd eq 'savetemplate' ) {
        MSwitch_savetemplate( $hash, $args[0], $args[1] );
        return;
    }
    if ( $cmd eq 'loadreadings' ) {
        my $ret = MSwitch_reloadreadings( $hash, $args[0] );
        return $ret;
    }
    if ( $cmd eq 'template' ) {
        my $ret = MSwitch_gettemplate( $hash, $args[0] );
        return $ret;
    }
    if ( $cmd eq 'reset_Switching_once' ) {
        MSwitch_Set_switching_once( $hash, $args[0], $args[1] );
        return;
    }
    if ( $cmd eq 'groupreload' ) {
        my $ret = MSwitch_reloaddevices( $hash, $args[0] );
        return $ret;
    }
    if ( $cmd eq 'notifyset' ) {
        my $ret = MSwitch_notifyset( $hash, $args[0] );
        return $ret;
    }
    if ( $cmd eq 'fullrestore' ) {
        my $ret = MSwitch_fullrestore( $hash, $args[0],$args[1] );
        return $ret;
    }
    if ( $cmd eq 'fullrestorelocal' ) {
        my $ret = MSwitch_fullrestorelocal( $hash, $args[0] );
        return $ret;
    }
	
	   if ( $cmd eq 'uploadlocal' ) {
        my $ret = MSwitch_uploadlocal( $hash, @args);
        return $ret;
	   }
	
    if ( $cmd eq 'getbackup' ) {
        my $ret = MSwitch_Get_Backup($hash);
        return $ret;
    }
    if ( $cmd eq 'fullbackup' ) {
        my $ret = MSwitch_FullBackup( $hash, $args[0] );
        return $ret;
    }
    if ( $cmd eq 'getbackupfile' ) {
        my $ret = MSwitch_Get_Backup_inhalt( $hash, $args[0] );
        return $ret;
    }
    if ( $cmd eq 'getdevices' ) {
        my $ret = MSwitch_Get_Devices($hash);
        return $ret;
    }
    if ( $cmd eq 'getraw' ) { my $ret = MSwitch_Getraw($hash); return $ret; }
    if ( $cmd eq 'whitelist' ) {
        my $ret = MSwitch_whitelist( $hash, $args[0] );
        return $ret;
    }
    if ( $cmd eq 'loadnotify' ) {
        my $ret = MSwitch_loadnotify( $hash, $args[0] );
        return $ret;
    }

	if ( $cmd eq 'reload_Assoziations' ) {
        my $ret = MSwitch_assoziation( $hash );
        return $ret;
    }
	
    if ( $cmd eq 'loadat' ) {
        my $ret = MSwitch_loadat( $hash, $args[0] );
        return $ret;
    }
    if ( $cmd eq 'clearlog' ) { MSwitch_clearlog($hash); return; }
    if ( $cmd eq 'setbridge' ) { MSwitch_setbridge( $hash, $args[0] ); return; }
    if ( $cmd eq 'logging' ) {
        MSwitch_Set_loggingwebjs( $hash, $args[0] );
        return;
    }
    if ( $cmd eq 'reset_device' ) {
        MSwitch_Set_ResetDevice( $hash, $name, $cmd, @args );
        return;
    }
    if ( $cmd eq 'loadHTTP' ) {
        MSwitch_PerformHttpRequest( $hash, $args[0] );
        return;
    }

    if ( $cmd eq 'Writesequenz' ) { MSwitch_Writesequenz($hash);  return; }
    if ( $cmd eq 'VUpdate' )      { MSwitch_VersionUpdate($hash); return; }

    if ( $cmd eq 'deletesinglelog' ) {
        my $ret = MSwitch_delete_singlelog( $hash, $args[0] );
        return;
    }
    if ( $cmd eq 'wait' ) {
		$showevents = MSwitch_checkselectedevent( $hash, "waiting" );
        readingsSingleUpdate( $hash, "waiting", ( time + $args[0] ),
            $showevents );
        return;
    }
    if ( $cmd eq 'sort_device' ) {
        readingsSingleUpdate( $hash, ".sortby", $args[0], 0 );
        return;
    }
    if ( $cmd eq 'fakeevent' ) {
        MSwitch_Check_Event( $hash, $args[0] );
        return;
    }
    if ( $cmd eq "set_trigger" ) {
        MSwitch_Set_SetTrigger( $hash, $name, $cmd, @args );
        return;
    }
    if ( $cmd eq "trigger" ) {
        MSwitch_Set_SetTrigger1( $hash, $name, $cmd, @args );
        return;
    }
    if ( $cmd eq "devices" ) {
        MSwitch_Set_Devices( $hash, $name, $cmd, @args );
        return;
    }
    if ( $cmd eq "details" ) {
        MSwitch_Set_Details( $hash, $name, $cmd, @args );
        return;
    }
	
	
	 if ( $cmd eq "detailsraw" ) {
        MSwitch_Set_Detailsraw( $hash, $name, $cmd, @args );
        return;
    }
	

if ( $cmd eq "toggle" && ReadingsVal( $name, "state", 'undef' ) eq "on" ) {$cmd = "off"}
if ( $cmd eq "toggle" && ReadingsVal( $name, "state", 'undef' ) eq "off" ) {$cmd = "on"}


    if ( $cmd eq "off" || $cmd eq "on" ) {
        MSwitch_Set_OnOff( $ic, $showevents, $devicemode, $delaymode, $hash,
            $name, $cmd, @args );	
        return;
    }

    if ( $cmd eq 'reset_cmd_count' ) {
        MSwitch_Set_ResetCmdCount( $hash, $name, $cmd, @args );
        return;
    }
    if ( $cmd eq 'reset_status_counter' ) {
        MSwitch_DeleteStatusReset($hash);
        return;
    }

    if ( $cmd eq 'reload_timer' ) {
        MSwitch_Set_ReloadTimer( $hash, $name, $cmd, @args );
        return;
    }
    if ( $cmd eq 'wizard' ) {
        MSwitch_Set_Wizard( $hash, $name, $cmd, @args );
        return;
    }
    if ( $cmd eq 'change_renamed' ) {
        MSwitch_Set_ChangeRenamed( $hash, $name, $cmd, @args );
        return;
		
	}

	if ( $cmd eq 'search_free' ) {
        
		MSwitch_Set_Freesearch( $hash, $name, $cmd, @args );
        return;
	
    }
    if ( $cmd eq 'exec_cmd_1' ) {
		
		
		MSwitch_LOG( $name, 6,"-> execute cmd1");

        MSwitch_Set_ExecCmd( $hash, $name, $cmd, @args );
        return;
    }
    if ( $cmd eq 'exec_cmd_2' ) {
		MSwitch_LOG( $name, 6,"-> execute cmd2");
        MSwitch_Set_ExecCmd( $hash, $name, $cmd, @args );
        return;
    }
    if ( $cmd eq 'addevent' ) {
        MSwitch_Set_AddEvent( $hash, $name, $cmd, @args );
        return;
    }
    if ( $cmd eq 'del_repeats' ) {
        MSwitch_Set_DelRepeats( $hash, $name, $cmd, @args );
        return;
    }
    if ( $cmd eq 'del_delays' ) {
		
		
		MSwitch_LOG( $name, 6, "-> deldelays L:" . __LINE__ );
		MSwitch_LOG( $name, 6, "-> args @args " .@args );
		
		
        MSwitch_Set_DelDelays( $hash, $name, $cmd, @args );
        return;
    }
    if ( $cmd eq 'del_history_data' ) {
        MSwitch_Set_DelHistory( $hash, $name, $cmd, @args );
        return;
    }
    if ( $cmd eq 'backup_MSwitch' ) {
        MSwitch_backup_this( $hash, "" );
        return;
    }

    if ( $cmd eq 'inactive' ) {
		$showevents = MSwitch_checkselectedevent( $hash, "state" );
        readingsSingleUpdate( $hash, "state", 'inactive', 1 );
        MSwitch_Clear_timer($hash);
        MSwitch_LOG( $name, 6, "-> Timer gelöscht L:" . __LINE__ );
        return;
    }

    if ( $cmd eq 'active' ) {
		$showevents = MSwitch_checkselectedevent( $hash, "state" );
        readingsSingleUpdate( $hash, "state", 'active', $showevents );
        MSwitch_Clear_timer($hash);
        MSwitch_Createtimer($hash);
        MSwitch_LOG( $name, 6, "-> Timer neu berechnet L:" . __LINE__ );
        return;
    }

    if ( $cmd eq 'saveconfig' ) {

        # configfile speichern
        $args[0] =~ s/\[s\]/ /g;
        MSwitch_saveconf( $hash, $args[0] );
        return;
    }
##
    if ( $cmd eq 'savesys' ) {

        # sysfile speichern
        MSwitch_savesys( $hash, $args[0] );
        MSwitch_defineWidgets($hash);
        return;
    }
##
    if ( $cmd eq "delcmds" ) {
        delete $data{MSwitch}{devicecmds1};
        delete $data{MSwitch}{last_devicecmd_save};
        return;
    }
##
    if ( $cmd eq "del_function_data" ) {
        delete $hash->{helper}{eventhistory};
        fhem("deletereading $name DIFFERENCE");
        fhem("deletereading $name TENDENCY");
        fhem("deletereading $name AVERAGE");
        return;
    }

##
    if ( $cmd eq "add_device" ) {
        MSwitch_Make_Undo($hash);

        delete $hash->{helper}{config};
        MSwitch_Add_Device( $hash, $args[0] );
        return;
    }
##
    if ( $cmd eq "del_device" ) {
        MSwitch_Make_Undo($hash);

        MSwitch_Del_Device( $hash, $args[0] );
        return;
    }
##
    if ( $cmd eq "del_trigger" ) {
        MSwitch_Make_Undo($hash);

        MSwitch_Delete_Triggermemory($hash);
        return;
    }

##

    if ( $cmd eq "Dynsetlist" || $cmd eq "Dynsetlist_clear" ) {
        my @lastsetlist = split( / /, ReadingsVal( $name, 'Dynsetlist', '' ) );
        my @setter = split( / /, @lastsetlist );
        for my $test (@lastsetlist) {
            my @gefischt = grep( /$test/, @setter );
            fhem("deletereading $name $test") if @gefischt < 1;
        }
		$showevents = MSwitch_checkselectedevent( $hash, $cmd );
		
        readingsSingleUpdate( $hash, $cmd, "@args", $showevents )
          if ( $cmd eq "Dynsetlist" );
        fhem("deletereading $name Dynsetlist")
          if ( $cmd eq "Dynsetlist_clear" );
		  
		MSwitch_triggerkorrektur($hash, $cmd);  
        return;
    }

##

    if ( $cmd eq "Dynsetlist_add" ) {
        my @lastsetlist = split( / /, ReadingsVal( $name, 'Dynsetlist', '' ) );
        my %newlist;
        for my $test (@lastsetlist) {
            $newlist{$test} = ReadingsVal( $name, $test, '' );
        }
        $newlist{ $args[0] } = '';
        my @artest = keys %newlist;
		$showevents = MSwitch_checkselectedevent( $hash, "Dynsetlist" );
        readingsSingleUpdate( $hash, 'Dynsetlist', "@artest", $showevents);
		
		MSwitch_triggerkorrektur($hash, $cmd);
        return;
    }

##

    if ( $cmd eq "Dynsetlist_delete" ) {
        my @lastsetlist = split( / /, ReadingsVal( $name, 'Dynsetlist', '' ) );
        my %newlist;
        for my $test (@lastsetlist) {
            $newlist{$test} = ReadingsVal( $name, $test, '' )
              if ( $test ne $args[0] );
        }
        my @artest = keys %newlist;
		
        readingsSingleUpdate( $hash, 'Dynsetlist', "@artest", 1 );
        fhem("deletereading $name $args[0]");
		MSwitch_triggerkorrektur($hash, $cmd);
		
        return;
    }
	
##	
	
	if ( $cmd eq "restore_lastStates" ) 
	{

		my $pfad ="";
		if ($args[0] eq "cmd1"){$pfad ="on";}
		if ($args[0] eq "cmd2"){$pfad ="off";}
		my $statearg = "deviceslaststate".$pfad;
		my @laststates = split (" ",$data{MSwitch}{$name}{lastStates}{$statearg});

		for my $devval (@laststates) {
			my  @DevState = split ("\:",$devval);
			my $inhalt  = $data{MSwitch}{$name}{lastStates}{$pfad}{$DevState[0]}{$DevState[1]};
			my $readingrear = "lastState_".$DevState[0]."_".$DevState[1];
			my $readingrearval =  ReadingsVal( $name, $readingrear, 'undef' );
			if ($inhalt eq "noDyn")
			{
			next if $readingrearval eq "";
			my $setting = "set $DevState[0] $DevState[1] $readingrearval";
			$setting =~ s/state //g;
			my $errors = AnalyzeCommandChain( undef, $setting );
				if ( defined($errors)) 
				{
					MSwitch_LOG( $name, 6,"LastState-ERROR : $errors -> Comand: $setting" );
				}
				
			}
			else{
				my @Pairs = split ("/",$inhalt);
				my @mapping = split ("/",$inhalt);
				my %map ;
				for my $maptmp (@mapping){
					next if $maptmp eq "";
					my @maptmp1 = split ("->",$maptmp);
					$map{$maptmp1[0]}=$maptmp1[1];
				}
				
					my $setter =  $map{$readingrearval};
					my $setting = "set $DevState[0] $setter";
					my $errors = AnalyzeCommandChain( undef, $setting );
					if ( defined($errors)) 
					{
						MSwitch_LOG( $name, 6,"LastState-ERROR : $errors -> Comand: $setting" );
					}
			}
		}
        return;
    }
	
## restore_lastStates:saved_from_cmd_1,saved_from_cmd_2

##########################
    # einlesen der genutzten Mswitch_widgets
    if ( AttrVal( $name, 'MSwitch_SysExtension', "0" ) ne "0" ) {
        for my $a ( keys %{ $data{MSwitch}{$name}{activeWidgets} } ) {
            my $checkreading = $data{MSwitch}{Widget}{$a}{reading};
            if ( $checkreading eq $cmd ) {
				$showevents = MSwitch_checkselectedevent( $hash, $cmd );
                readingsSingleUpdate( $hash, $cmd, "@args", $showevents );
				MSwitch_triggerkorrektur($hash, $cmd);
                return;
            }
        }

        # checkaktiv widgets und erstelle set für reading
        for my $a ( keys %{ $data{MSwitch}{$name}{activeWidgets} } ) {
            $setwidget .= $data{MSwitch}{Widget}{$a}{reading} . " ";
        }
        chop $setwidget;
    }

########################
    # einlesen MSwitch dyn setlist
    # mswitch dyn setlist
    my $mswitchsetlist = AttrVal( $name, 'MSwitch_setList', "undef" );
    my @arraydynsetlist;
    my @arraydynreadinglist;
    my $dynsetlist = "";
    if ( $mswitchsetlist ne "undef" ) {
        my @dynsetlist = split( / /, $mswitchsetlist );
        for my $test (@dynsetlist) {
            if ( $test =~ m/(.*)\[(.*)\]:?(.*)/ ) {
                my @found_devices = devspec2array($2);
                my $s1            = $1;
                my $s2            = $2;
                my $s3            = $3;
                if ( $s1 ne "" && $1 =~ m/.*:/ ) {
                    my $reading = $s1;
                    chop($reading);
                    push @arraydynsetlist, $reading;
                    $dynlist = join( ',', @found_devices );
                    $dynsetlist .= $reading . ":" . $dynlist . " ";
                }

                if ( $s3 ne "" ) {
                    my $sets            = $s3;
                    my @test            = split( /,/, $sets );
                    my $namezusatzback  = $sets;
                    my $namezusatzfront = $s1;
                    for my $test1 (@found_devices) {
                        if ( $sets eq "Arg" ) {
                            push @arraydynsetlist, $test1;
                        }
                        else {
                            # nothing
                        }
                        push @arraydynsetlist, $test1 . ":" . $sets;
                    }
                    @arraydynreadinglist = @found_devices;
                    $dynsetlist = join( ' ', @arraydynsetlist );
                }
            }
            else {
                $dynsetlist .= $test;
            }
        }

    }
	
############## einsetzen des restore lastStates	

my $lastStates ="";
if ( AttrVal( $name, 'MSwitch_lastState', 'undef' ) ne "undef" ) { 
$lastStates="restore_lastStates:cmd1,cmd2"; 
}

###########################

    #dynsetlist enlesen
    # setlist einlesen

    my $returnblank = "";
    if ( !defined $args[0] ) { $args[0] = ''; }
    my $setList = AttrVal( $name, "setList", " " );
    $setList =~ s/\n/ /g;
    my $dynsetlist1 = "";
    my $dynsetentry = "";

    # funktion nicht aktiv
    if ( AttrVal( $name, 'MSwitch_Expert', "0" ) eq '1' ) {
        $dynsetentry =
"Dynsetlist:textField-long Dynsetlist_clear:noArg Dynsetlist_add Dynsetlist_delete ";
        $dynsetlist1 = ReadingsVal( $name, 'Dynsetlist', '' );
        $dynsetlist1 =~ s/\n/ /g;
############################

        if ( $dynsetlist1 ne "" ) {
            my @dynsetlisttest = split( / /, $dynsetlist1 );
            if ( $cmd ne "?" ) {
                my @testarray = ( grep( /$cmd/, @dynsetlisttest ) );
                if ( @testarray > 0 ) {
				$showevents = MSwitch_checkselectedevent( $hash, $cmd );
				
                    readingsSingleUpdate( $hash, $cmd, "@args", $showevents );
					
					MSwitch_triggerkorrektur($hash, $cmd);
                    $returnblank = "return";
                }
            }
            $setList .= " " . $dynsetlist1;
        }
    }

###############
    my %setlist;

    # nur bei funktionen in setlist !!!!
    if ( AttrVal( $name, "MSwitch_Selftrigger_always", 0 ) > 0 and $cmd ne "?" )
    {
        my $atts = $setList;
        my @testarray = split( " ", $atts );
        for (@testarray) {
            my ( $arg1, $arg2 ) = split( ":", $_, 2 );
            if ( !defined $arg2 or $arg2 eq "" ) { $arg2 = "noArg" }
            $setlist{$arg1} = $arg2;
        }

        for (@arraydynsetlist) {
            my ( $arg1, $arg2 ) = split( ":", $_, 2 );
            if ( !defined $arg2 or $arg2 eq "" ) { $arg2 = "noArg" }
            $setlist{$arg1} = $arg2;
        }

        if ( defined $setlist{$cmd} ) {
            if ( defined $args[0] || $args[0] ne "" ) {
                $hash->{helper}{restartseltrigger} =
                  "MSwitch_Self:" . $cmd . ":" . "@args";
                MSwitch_Restartselftrigger($hash);

                $returnblank = "return";
            }
        }
    }

#########################

    if ( !exists( $sets{$cmd} ) ) {
        my @cList;
        # Overwrite %sets with setList
        my $atts = $setList;

        my @testarray = split( " ", $atts );
        for (@testarray) {
            my ( $arg1, $arg2 ) = split( ":", $_, 2 );
            if ( !defined $arg2 or $arg2 eq "" ) { $arg2 = "noArg" }
            $setlist{$arg1} = $arg2;
        }
        for my $k ( sort keys %sets ) {
            my $opts;
            $opts = $sets{$k};
            $opts = $setlist{$k} if ( exists( $setlist{$k} ) );
            if ( defined($opts) ) {
                push( @cList, $k . ':' . $opts );
            }
            else {
                push( @cList, $k );
            }
        }    # end foreach

        # unbekannt
        if ( ReadingsVal( $name, '.change', '' ) ne '' ) {
            return "Unknown argument $cmd, choose one of "
              if ( $name eq "test" );
        }

        # bearbeite setlist und readinglist
##############################
        if ( $cmd ne "?" ) {
            my @sl       = split( " ", AttrVal( $name, "setList", "" ) );
            my $re       = qr/$cmd/;
            my @gefischt = grep( /$re/, @sl );
            if ( @sl && grep /$re/, @sl ) {
                my @rl = split( " ", AttrVal( $name, "readingList", "" ) );
                if ( @rl && grep /$re/, @rl ) {
					$showevents = MSwitch_checkselectedevent( $hash, $cmd );
					
                    readingsSingleUpdate( $hash, $cmd, "@args", $showevents );
					MSwitch_triggerkorrektur($hash, $cmd);
                }
                else {
					$showevents = MSwitch_checkselectedevent( $hash, "state" );
					
                    readingsSingleUpdate( $hash, "state", $cmd . " @args", $showevents );
					MSwitch_triggerkorrektur($hash, $cmd);
                }
				
                return;
            }
            @gefischt = grep( /$re/, @arraydynsetlist );
            if ( @arraydynsetlist && grep /$re/, @arraydynsetlist ) {
				$showevents = MSwitch_checkselectedevent( $hash, $cmd );
				
                readingsSingleUpdate( $hash, $cmd, "@args",$showevents );
				MSwitch_triggerkorrektur($hash, $cmd);
                return;
            }

##############################
            # dummy state setzen und exit
            if ( $devicemode eq "Dummy" ) {
                if ( $cmd eq "on" || $cmd eq "off" ) {
					$showevents = MSwitch_checkselectedevent( $hash, $cmd );
                    readingsSingleUpdate( $hash, "state", $cmd . " @args", $showevents );
					MSwitch_triggerkorrektur($hash, $cmd);
                    return;
                }
                else {
                    if ( AttrVal( $name, 'useSetExtensions', "0" ) eq '1' ) {
                        return SetExtensions( $hash, $setList, $name, $cmd,
                            @args );
                    }
                    else {
                        return;
                    }
                }
            }

         }

        if ( $returnblank eq "return" ) { return; }

        my $statistic = "";
        my $alert     = "";
        my $zusatz ="$dynsetlist1 $dynsetentry $alert $dynsetlist $setList $setwidget $statistic";
        $zusatz .= " refreshConfig:noArg" if $name eq 'MSwitch_Config' && ReadingsVal($name,'.msconfig',0) eq '1';
        if ( exists $hash->{helper}{config}
            && $hash->{helper}{config} eq "no_config" )
        {
            # rückgabe für leeres/neues device
            my $choice = MSwitch_Generator_LegacySetChoice($hash);
            return "Unknown argument $cmd, choose one of $choice";
        }

        if ( AttrVal( $name, 'MSwitch_Modul_Mode', "0" ) eq '1' ) {
            # rückgabe modulmode - no sets
            return "Unknown argument $cmd, choose one of $zusatz";
        }

        if ( $devicemode eq "Full" ) {
            $zusatz .= " " . $special;
        }

        if (   $devicemode eq "Notify"
            || $devicemode eq "Toggle"
            || $devicemode eq "Full" )
        {
            return "Unknown argument $cmd, choose one of $setline $zusatz $lastStates";
        }

####################################

        if ( $devicemode eq "Dummy" ) {
            $zusatz .= " " . $special;
            if ( AttrVal( $name, 'useSetExtensions', "0" ) eq '1' ) 
			{
                return SetExtensions( $hash, $setList, $name, $cmd, @args );
            }
            else 
			{
			MSwitch_LOG( $name, 6, "$setline " . $setList. " $zusatz");
			return "Unknown argument $cmd, choose one of $setline" . " " . " $zusatz";
            }
        }
        return;
    }

### ende der sets prüfung
##############################
    return;
}

###################################

sub MSwitch_triggerkorrektur($$) {
my ( $hash, $cmd ) = @_;
    my $name = $hash->{NAME};
    # teste auf dynamischen trigger und änderung
    my $argument = ReadingsVal( $name, '.Trigger_Whitelist', '' );
	MSwitch_LOG( $name, 6,"-> check dynamic trigger : $argument");
	MSwitch_LOG( $name, 6,"-> cmd : $cmd");
    if ( $argument =~ m/\[(.*)\:(.*)\]/ ) {
        $argument =~ s/\$SELF/$name/g;
        my $test1 = "[$name:$cmd]";
        if ( $test1 eq $argument ) {
            $argument = MSwitch_check_setmagic_i( $hash, $argument );
			MSwitch_LOG( $name, 6,"-> return from setmagic: $argument");
            $hash->{NOTIFYDEV} = $argument;
        }
    }
}

##################################

sub MSwitch_Cmd(@) {

    my ( $hash, @cmdpool ) = @_;
    my $Name = $hash->{NAME};
    my @timers = split / /, $hash->{helper}{delaytimers};
    delete $hash->{helper}{delaytimers};
    my $fullstring = join( '[|]', @cmdpool );
	
	
	
	
	MSwitch_LOG( $Name, 6,"##########################\n##########################-> TESTE AUF Switching Once L:" . __LINE__ );
	
	
	
	
    if ( AttrVal( $Name, 'MSwitch_Switching_once', 0 ) == 1
        && $fullstring eq $hash->{helper}{lastexecute} )
    {
        MSwitch_LOG( $Name, 6,"-> Ausführung Befehlsstapel abgebrochen, Stapel wurde bereits ausgeführt\n(attr MSwitch_Switching_once gesetzt) L:" . __LINE__ );
        return;
    }

    my $lastdevice;
    my $showevents = AttrVal( $Name, "MSwitch_generate_Events", 0 );
    if ( AttrVal( $Name, 'MSwitch_Debug', '0' ) ne "0" ) { $showevents = 1 }
    my %devicedetails = MSwitch_makeCmdHash($Name);

    for my $cmds (@cmdpool) {
        if ( $cmds =~ m/\[TIMER\].*/ ) {
            $cmds =~ m/\[NUMBER(.*?)](.*)/;
            my $number = $1;
            my $string = $2;
            $string =~ s/#\[MSNL\]/\n/g;
            my $timecondition = $timers[$number];
            $string =~ s/TIMECOND/$timecondition/g;
            MSwitch_LOG( $Name, 6, "-> setze Timer: $string L:" . __LINE__ );
            $hash->{helper}{delays}{$string} = $timecondition;
            InternalTimer( $timecondition, "MSwitch_Restartcmd", $string );
            next;
        }

        my @cut = split( /\|/, $cmds );
        $cmds = $cut[0];

        #ersetze platzhakter vor ausführung
        my $device = $cut[1];
        my $zweig  = $cut[2];

        $lastdevice = $device;
        my $toggle = '';
        if ( $cmds =~ m/set (.*)(MSwitchtoggle)(.*)/ ) {
            $toggle = $cmds;
            $cmds = MSwitch_toggle( $hash, $cmds );
        }

        if ( AttrVal( $Name, 'MSwitch_Expert', "0" ) eq '1'
            && $devicedetails{ $device . '_repeatcount' } ne '' )
        {
            my $x = 0;
            while ( $devicedetails{ $device . '_repeatcount' } =~
                m/\[(.*)\:(.*)\]/ )
            {
                $x++;    # exit
                last if $x > 20;    # exitg
                my $setmagic = ReadingsVal( $1, $2, 0 );
                $devicedetails{ $device . '_repeatcount' } = $setmagic;
            }
        }

        if ( AttrVal( $Name, 'MSwitch_Expert', "0" ) eq '1'
            && $devicedetails{ $device . '_repeattime' } ne '' )
        {
            my $x = 0;
            while (
                $devicedetails{ $device . '_repeattime' } =~ m/\[(.*)\:(.*)\]/ )
            {
                $x++;    # exit
                last if $x > 20;    # exitg
                my $setmagic = ReadingsVal( $1, $2, 0 );
                $devicedetails{ $device . '_repeattime' } = $setmagic;
            }
        }

        if (   AttrVal( $Name, 'MSwitch_Expert', "0" ) eq '1'
            && $devicedetails{ $device . '_repeatcount' } > 0
            && $devicedetails{ $device . '_repeattime' } > 0 )
        {
            my $i;
            for (
                $i = 1 ;
                $i <= $devicedetails{ $device . '_repeatcount' } ;
                $i++
              )
            {
                my $msg = $cmds . "|" . $Name;
                if ( $toggle ne '' ) {
                    $msg = $toggle . "|" . $Name;
                }
                my $timecond = gettimeofday() +
                  ( ( $i + 1 ) * $devicedetails{ $device . '_repeattime' } );
                $msg .= "|" . $timecond . "|" . $device . "|" . $zweig;
                $hash->{helper}{repeats}{$timecond} = "$msg";
                MSwitch_LOG( $Name, 6, "-> setze Wiederholungen L:" . __LINE__ );
                InternalTimer( $timecond, "MSwitch_repeat", $msg );
            }
        }

        my $todec = $cmds;
        $cmds = MSwitch_dec( $hash, $todec );

############################
        # debug2 mode , kein execute
        if ( AttrVal( $Name, 'MSwitch_Debug', "0" ) eq '2' ) {
            MSwitch_LOG( $Name, 6,"-> ausgeführter Befehl:\n-> $cmds \nL:" . __LINE__ );
        }
        else {
            if ( $cmds =~ m/(\{)(.*)(\})/ ) {
                $cmds =~ s/\[SR\]/\|/g;
                MSwitch_LOG( $Name, 6,"-> ausgeführter Befehl auf Perlebene:\n-> $cmds L:" . __LINE__ );
                my $out;
                {
                    no warnings;
                    $out = eval($cmds);
                    if ($@) {
                        MSwitch_LOG( $Name, 1,"MSwitch_Set: ERROR $cmds: $@ " . __LINE__ );
                    }
                }
            }
            else {
                MSwitch_LOG( $Name, 6,"-> ausgeführter Befehl auf Fhemebene:\n-> $cmds \nL:". __LINE__ );
                my $errors = AnalyzeCommandChain( undef, $cmds );
                if ( defined($errors) and $errors ne "OK" ) {
                MSwitch_LOG( $Name, 1,"MSwitch_Set: ERROR $cmds: $errors " . __LINE__ );
                }
            }
        }
#############################
    }
    my $showpool = join( ',', @cmdpool );

    if ( length($showpool) > 100 ) {
        $showpool = substr( $showpool, 0, 100 ) . '....';
    }
	$showevents = MSwitch_checkselectedevent( $hash, "last_exec_cmd" );
    readingsSingleUpdate( $hash, "last_exec_cmd", $showpool, $showevents )
      if $showpool ne '';

    $hash->{helper}{lastexecute} = $fullstring;
    return;
}
####################
sub MSwitch_toggle($$) {

    my @cmds;
    my $anzcmds;
    my @muster;
    my $anzmuster;
    my $reading = 'state';
    my ( $hash, $cmds ) = @_;
    my $Name = $hash->{NAME};
    my $showevents = AttrVal( $Name, "MSwitch_generate_Events", 0 );
    if ( AttrVal( $Name, 'MSwitch_Debug', '0' ) ne "0" ) { $showevents = 1 }

	MSwitch_LOG( $Name, 6,"\n---------- SUB TOGGLE ----------\n- ausführung Toggle");
	MSwitch_LOG( $Name, 6,"-> cmds $cmds ");

    $cmds =~ s/#\[SR\]/|/g;
    $cmds =~ m/(set) (.*)( )MSwitchtoggle (.*)/;

    my $devicename = $2;
    my $newcomand  = $1 . " " . $2 . " ";
	MSwitch_LOG( $Name, 6,"-> cmds $cmds ");
	MSwitch_LOG( $Name, 6,"-> devicename $devicename ");
	MSwitch_LOG( $Name, 6,"-> s4 $4 ");

    if ( $2 eq "MSwitch_Self" ) {
        $newcomand  = $1 . " " . $Name . " ";
        $devicename = $Name;
    }

	MSwitch_LOG( $Name, 6,"-> newcomand $newcomand ");


    my @togglepart = split( /:/, $4 );
    my $trenner = ",";

	MSwitch_LOG( $Name, 6,"-> trenner $trenner ");
	MSwitch_LOG( $Name, 6,"-> togglepart @togglepart ");

    if ( $togglepart[0] =~ m/^\[(.)\]/ ) 
	{
		MSwitch_LOG( $Name, 6,"-> Option 1 ");
        if ( $togglepart[0] =~ m/^\[\|\]/ ) 
		{
            $togglepart[0] = "\\|";
        }
        $trenner = $togglepart[0];
        $trenner =~ s/\[//g;
        $trenner =~ s/\]//g;
        shift @togglepart;
    }

    if ( $togglepart[0] ) 
	{
		MSwitch_LOG( $Name, 6,"-> Option 2 ");
        $togglepart[0] =~ s/\[//g;
        $togglepart[0] =~ s/\]//g;
        @cmds = split( /$trenner/, $togglepart[0] );
        $anzcmds = @cmds;
    }

    if ( $togglepart[1] )
	{
		MSwitch_LOG( $Name, 6,"-> Option 3 ");

        $togglepart[1] =~ s/\[//g;
        $togglepart[1] =~ s/\]//g;
        @muster = split( /$trenner/, $togglepart[1] );
        $anzmuster = @cmds;
    }
    else 
	{
	MSwitch_LOG( $Name, 6,"-> Option 4 ");

        @muster    = @cmds;
        $anzmuster = $anzcmds;
    }
	
	
    if ( $togglepart[2] ) {
			MSwitch_LOG( $Name, 6,"-> Option 5 ");
	
        $togglepart[2] =~ s/\[//g;
        $togglepart[2] =~ s/\]//g;
        $reading = $togglepart[2];
    }

    my $aktstate;
    if ( $reading eq "MSwitch_Self" or $reading eq "MSwitch_self" ) 
	{
       $aktstate = ReadingsVal( $Name, 'last_toggle_state', 'undef' );
       MSwitch_LOG( $Name, 6, "-> aktueller state des devices: $aktstate L:" . __LINE__ );
    }
    else {
       $aktstate = ReadingsVal( $devicename, $reading, 'undef' );
		MSwitch_LOG( $Name, 6, "-> reading $reading L:" . __LINE__ );
		MSwitch_LOG( $Name, 6, "-> devicename $devicename L:" . __LINE__ );
		MSwitch_LOG( $Name, 6, "-> aktueller state des devices: $aktstate L:" . __LINE__ );
    }

    my $foundmuster;
    for ( my $i = 0 ; $i < $anzmuster ; $i++ ) {
        if ( $muster[$i] eq $aktstate ) {
            $foundmuster = $i;
            last;
        }
    }

    my $nextpos = 0;
    if ( defined $cmds[ $foundmuster + 1 ] ) {
        $nextpos = $foundmuster + 1;
    }

    my $nextcmd = $cmds[$nextpos];
    $newcomand .= $nextcmd;
	$showevents = MSwitch_checkselectedevent( $hash, "last_toggle_state" );
    readingsSingleUpdate( $hash, "last_toggle_state", $nextcmd, $showevents );
    MSwitch_LOG( $Name, 6, "-> Toggle Rückgabe:\n-> $newcomand \nL:" . __LINE__ );
    return $newcomand;
}

######################################

sub MSwitch_Log_Event(@) {
    my ( $hash, $msg, $me ) = @_;
    my $Name          = $hash->{NAME};
    my $triggerdevice = ReadingsVal( $Name, '.Trigger_device', 'no_trigger' );
    my $re            = qr/$triggerdevice/;
    if ( $triggerdevice eq 'no_trigger' ) {
        delete $hash->{helper}{writelog};
        return;
    }

    if (   $triggerdevice ne 'Logfile'
        && $triggerdevice ne 'all_events'
        && ( $hash->{helper}{writelog} !~ /$re/ ) )
    {
        delete $hash->{helper}{writelog};
        return;
    }

    MSwitch_Check_Event( $hash, $hash );
    delete $hash->{helper}{writelog};
    return;
}

##############################

sub MSwitch_Attr(@) {
    my ( $cmd, $name, $aName, $aVal ) = @_;
    my $hash = $defs{$name};

    if ( !defined $aVal ) { $aVal = ""; }

    # A userattr or an old configuration can still mention a retired name.
    if (MSwitch_UI_RetiredAttr($aName)) {
        return "$aName is no longer supported" if $cmd eq 'set';
        return;
    }
### Debug
    if ( defined $aVal && $aVal ne "" && $aName eq 'MSwitch_Debug' ) {
        if ( ( $aVal == 0 || $aVal == 1 || $aVal == 2 || $aVal == 3 ) ) {
            delete $hash->{READINGS}{Bulkfrom};
            delete $hash->{READINGS}{Device_Affected};
            delete $hash->{READINGS}{Device_Affected_Details};
			delete $data{MSwitch}{$name}{TCond};
            delete $hash->{READINGS}{Device_Events};
        }
    }
## statusCounter

    if ( $init_done && $aName eq 'MSwitch_State_Counter' ) {
        readingsDelete( $hash, "last_ON_OFF_switch" );
        readingsDelete( $hash, "off_time" );
        readingsDelete( $hash, "on_time" );
        readingsDelete( $hash, "off_count" );
        readingsDelete( $hash, "on_count" );
        my $timecond = gettimeofday() + 2;
        InternalTimer( $timecond, "MSwitch_Createtimer", $hash );
        return;
    }

## INIT
    if ( $aName eq 'MSwitch_INIT' ) {
        if ( $aVal eq 'save' ) {
            $hash->{MSwitch_Init} = 'fhem.save';
        }

        if ( $aVal eq 'cfg' ) {
            $hash->{MSwitch_Init} = 'fhem.cfg';
        }
        return;
    }

## statistik
    if ( $aName eq 'MSwitch_Statistic' && $aVal eq '1' ) {

        delete $hash->{helper}{statistics};
        delete $hash->{helper}{statistics}{notifyloop_incomming_names};
        $hash->{helper}{statistics}{sortout_from_grep} = 0;
    }

    if ( $aName eq 'MSwitch_Statistic' && $aVal eq '0' ) {
        delete $hash->{helper}{statistics};
        delete $hash->{helper}{statistics}{notifyloop_incomming_names};
    }

    # random

    if ( $aName eq 'MSwitch_RandomTime' && $aVal ne '' ) {
        if ( $aVal !~
            m/([0-9]{2}:[0-9]{2}:[0-9]{2}-[0-9]{2}:[0-9]{2}:[0-9]{2})/ )
        {
            return 'wrong syntax !<br>the syntax must be: HH:MM:SS-HH:MM:SS';
        }
        else {
            $aVal =~ s/\://g;
            my @test = split( /-/, $aVal );
            if ( $test[0] >= $test[1] ) {
                return
                    'fist '
                  . $test[0]
                  . ' parameter must be lower than second parameter '
                  . $test[1];
            }
        }
        return;
    }
## RandomTime
    if ( $aName eq 'MSwitch_RandomTime' && $aVal ne '' ) {
        if ( $aVal !~
            m/([0-9]{2}:[0-9]{2}:[0-9]{2}-[0-9]{2}:[0-9]{2}:[0-9]{2})/ )
        {
            return 'wrong syntax !<br>the syntax must be: HH:MM:SS-HH:MM:SS';
        }
        else {
            $aVal =~ s/\://g;
            my @test = split( /-/, $aVal );
            if ( $test[0] >= $test[1] ) {
                return
                    'fist '
                  . $test[0]
                  . ' parameter must be lower than second parameter '
                  . $test[1];
            }
        }
        return;
    }

## ReadLog
    if ( $cmd eq "set" && $aName eq "MSwitch_Read_Log" ) {
        if ( defined($aVal) && $aVal eq "1" ) {
            $logInform{$name} = sub($$) {
                my ( $me, $msg ) = @_;
                return if ( defined( $hash->{helper}{writelog} ) );
                $hash->{helper}{writelog} = $msg;
                MSwitch_Log_Event( $hash, $msg, $me );
              }
        }
        else {
            delete $hash->{helper}{writelog};
            delete $logInform{$name};
        }
    }

## DeviceGroups
    if ( $cmd eq 'set' && $aName eq 'MSwitch_Device_Groups' ) {
        delete $data{MSwitch}{$name}{groups};
        fhem("deletereading $name MSGroup_.*");
        my @gset = split( /\n/, $aVal );
        for my $line (@gset) {
            my @lineset = split( /->/, $line );
            $data{MSwitch}{$name}{groups}{ $lineset[0] } = $lineset[1];
            my $gruppenname = "MSGroup_$lineset[0]";
            readingsSingleUpdate( $hash, $gruppenname, $lineset[1], 0 );
        }
        return;
    }

## LastState
    if ( $cmd eq 'set' && $aName eq 'MSwitch_lastState' ) {
		my $showevents=0;
		delete $data{MSwitch}{$name}{lastStates};
		fhem("deletereading $name lastState_.*");
		my @Deviceslaststateon;
		my @Deviceslaststateoff;
		my @gset = split( /,/, $aVal );	
        for my $line (@gset) {
			my @lineset = split( /:/, $line );
			
			if ( !defined $lineset[3] ){$lineset[3] = "noDyn"};
			if ( $lineset[3] eq "" ){$lineset[3] = "noDyn"};
			if ($lineset[0] == 1){
			$data{MSwitch}{$name}{lastStates}{on}{$lineset[1]}{$lineset[2]}=$lineset[3];
			readingsSingleUpdate( $hash, "lastState_".$lineset[1]."_".$lineset[2], 'undef', $showevents );
			push( @Deviceslaststateon, $lineset[1].":".$lineset[2]  );
			}
			
			if ($lineset[0] == 2){
			$data{MSwitch}{$name}{lastStates}{off}{$lineset[1]}{$lineset[2]}=$lineset[3];
			readingsSingleUpdate( $hash, "lastState_".$lineset[1]."_".$lineset[2], 'undef', $showevents );
			push( @Deviceslaststateoff, $lineset[1].":".$lineset[2]  );
			}
		}
		$data{MSwitch}{$name}{lastStates}{deviceslaststateon}="@Deviceslaststateon";
		$data{MSwitch}{$name}{lastStates}{deviceslaststateoff}="@Deviceslaststateoff";
		return;
	}

## Readings

    if ( $cmd eq 'set' && $aName eq 'MSwitch_Readings' ) {
        delete $data{MSwitch}{$name}{Readings};
        my $readings = $aVal . ",";
        $readings =~ s/\n//g;
        my $x = 0;    # exit
        while ( $readings =~ m/(.*?\})(,)(.*)/ ) {
            $x++;
            last if $x > 10;
            my $first = $1;
            $readings = $3;
            chop $first;
            my ( $key, $inhalt ) = split( /{/, $first );
            $key =~ s/ //g;
            $data{MSwitch}{$name}{Readings}{$key} = $inhalt;
        }
        return;
    }

################################

    if ( $cmd eq 'set' && $aName eq 'MSwitch_EventMap' ) {
        delete $data{MSwitch}{$name}{Eventmap};
        my $evantmaps = $aVal;
        my $trenner   = " ";
        # suche trennzeichen
        if ( $evantmaps =~ m/^([^a-zA_Z])(.*)/ ) {
            $trenner   = $1;
            $evantmaps = $2;
        }
        my @mappaare = split( /$trenner/, $evantmaps );
        for my $paar (@mappaare) {
            $paar =~ s/\\:/[#dp]/g;
            my ( $key, $inhalt ) = split( /:/, $paar, 2 );
            $data{MSwitch}{$name}{Eventmap}{$key} = $inhalt;
        }
        return;
    }

###################################

## EventWait
    if ( $cmd eq 'set' && $aName eq 'MSwitch_Event_Wait' ) {
        delete $data{MSwitch}{$name}{eventwait};
        my @gset = split( /\n/, $aVal );
        for my $line (@gset) {
            my @lineset = split( /->/, $line );
            my @testwild = split( /:/, $lineset[0] );
            if ( $testwild[2] =~ m/^\.\*..*/s ) {
                # teile lineset
                my @linesetparts = split( /:/, $lineset[0] );
                my $linepart = $linesetparts[0] . ":" . $linesetparts[1];
                $testwild[2] =~ s/\.\*//g;
                $testwild[2] =~ s/\[//g;
                $testwild[2] =~ s/]//g;
                $data{MSwitch}{$name}{eventwaitwild}{$linepart}{ $testwild[2] }
                  = $lineset[1];
                next;
            }
            $data{MSwitch}{$name}{eventwait}{ $lineset[0] } = $lineset[1];
        }
        return;
    }

    if ( $cmd eq 'del' && $aName eq 'MSwitch_Event_Wait' ) {
        delete $data{MSwitch}{$name}{eventwait};
        return;
    }

## SysExtension
    if ( $cmd eq 'set' && $aName eq 'MSwitch_SysExtension' ) {
        if ( $aVal == 0 ) {
            delete $data{MSwitch}{$name}{activeWidgets};
        }
        if ( $aVal == 1 || $aVal == 2 ) {
            MSwitch_defineWidgets($hash);
        }
    }

## DeleteCMDs
    if ( $cmd eq 'set' && $aName eq 'MSwitch_DeleteCMDs' ) {
        delete $data{MSwitch}{devicecmds1};
        delete $data{MSwitch}{last_devicecmd_save};
    }

## Snippet
    if ( $cmd eq 'set' && $aName eq 'MSwitch_Snippet' ) {
        delete $data{MSwitch}{$name}{snippet};
        my @snips = split( /\n/, $aVal );
        my $aktsnippetnumber;
        my $aktsnippet = "";
        for my $line (@snips) {
			
            #if ( $line =~ m/^\[Snippet:([\d]{1,3})\]$/ ) 
			
			if ( $line =~ m/^\[Snippet:(.*?)\]$/ ) 
			{
                $aktsnippet       = "";
                $aktsnippetnumber = $1;
                next;
            }
            $data{MSwitch}{$name}{snippet}{$aktsnippetnumber} .= $line . "\n";
        }
        return;
    }
	
### selected events
   if ( $cmd eq 'set' && $aName eq 'MSwitch_generate_Events_selected' ) {

	delete $hash->{helper}{selectedevents};
	my @evlist = split( /,/, $aVal );
	for my $line (@evlist) {
		$hash->{helper}{selectedevents}{$line}=1;
	}
   }
	

## Event Counter
    if ( $cmd eq 'set' && $aName eq 'MSwitch_Reset_EVT_CMD1_COUNT' ) {
		
		
		
		my $showevents = MSwitch_checkselectedevent( $hash, "EVT_CMD1_COUNT" );
        readingsSingleUpdate( $hash, "EVT_CMD1_COUNT", 0, $showevents );
    }
    if ( $cmd eq 'set' && $aName eq 'MSwitch_Reset_EVT_CMD2_COUNT' ) {
		my $showevents = MSwitch_checkselectedevent( $hash, "EVT_CMD2_COUNT" );
        readingsSingleUpdate( $hash, "EVT_CMD2_COUNT", 0, $showevents );
    }

## disable
    if ( $cmd eq 'set' && $aName eq 'disable' && $aVal == 1 ) {
        $hash->{NOTIFYDEV} = 'no_trigger';
        MSwitch_Delete_Delay( $hash, 'all' );
        MSwitch_Clear_timer($hash);
    }

    if ( $cmd eq 'set' && $aName eq 'disable' && $aVal == 0 ) {
        delete $hash->{helper}{savemodeblock};
        delete $hash->{READINGS}{Safemode};
        MSwitch_Createtimer($hash);

        if ( ReadingsVal( $name, '.Trigger_device', 'no_trigger' ) ne
            'no_trigger'
            and ReadingsVal( $name, '.Trigger_device', 'no_trigger' ) ne
            "MSwitch_Self" )
        {
            $hash->{NOTIFYDEV} =
              ReadingsVal( $name, '.Trigger_device', 'no_trigger' );
        }

        if ( $init_done == 1
            and ReadingsVal( $name, '.Trigger_device', 'no_trigger' ) eq
            "MSwitch_Self" )
        {
            $hash->{NOTIFYDEV} = $name;
        }
        return;
    }

## Mswitch CMDs

    if ( $aName eq 'MSwitch_Activate_MSwitchcmds' && $aVal == 1 ) {
        addToAttrList('MSwitchcmd');
    }

## Debug
    if ( defined $aVal && $aName eq 'MSwitch_Debug' && $aVal eq '0' ) {
		 my $pfad =  AttrVal( 'global', 'logdir', './log/' ) ;
			unlink($pfad."/MSwitch_debug_$name.log");

    }

    if ( defined $aVal
        && ( $aName eq 'MSwitch_Debug' && ( $aVal eq '2' || $aVal eq '3' ) ) )
    {
        MSwitch_clearlog($hash);
    }

############ FULL / TOGGLE

    if ( $init_done && $aName eq 'MSwitch_Mode' ) {
        readingsDelete( $hash, "last_ON_OFF_switch" );
        readingsDelete( $hash, "off_time" );
        readingsDelete( $hash, "on_time" );
        readingsDelete( $hash, "off_count" );
        readingsDelete( $hash, "on_count" );
    }

    if ( $aName eq 'MSwitch_Mode' && ( $aVal eq 'Full' || $aVal eq 'Toggle' ) )
    {
        delete $hash->{helper}{config};
        my $cs = "setstate $name ???";
        my $errors = AnalyzeCommandChain( undef, $cs );
        $hash->{MODEL} = 'Full' . " " . $version   if $aVal eq 'Full';
        $hash->{MODEL} = 'Toggle' . " " . $version if $aVal eq 'Toggle';
        setDevAttrList( $name, $attrresetlist );
        if ($init_done) {
            if ( ReadingsVal( $name, '.Trigger_device', '' ) ne '' ) {
                $hash->{NOTIFYDEV} =
                  ReadingsVal( $name, '.Trigger_device', '' );
            }
            else {
                $hash->{NOTIFYDEV} = 'no_trigger';
            }
        }
        else {
            $hash->{NOTIFYDEV} = 'global';
        }
    }

############ DUMMY ohne  Selftrigger

    if (   $init_done
        && $aName eq 'MSwitch_Selftrigger_always'
        && AttrVal( $name, 'MSwitch_Mode', '' ) eq "Dummy" )
    {
        if ( $aVal eq '1' ) {
            setDevAttrList( $name, $attractivedummy );
        }

        if ( $aVal eq '0' ) {
            fhem("deleteattr $name MSwitch_Include_Webcmds");
            fhem("deleteattr $name MSwitch_Include_MSwitchcmds");
            fhem("deleteattr $name MSwitch_Include_Devicecmds");
            fhem("deleteattr $name MSwitch_Safemode");
            fhem("deleteattr $name MSwitch_Extensions");
            fhem("deleteattr $name MSwitch_Delete_Delays");
            fhem("deleteattr $name MSwitch_Debug");
            fhem("deleteattr $name MSwitch_Eventhistory");
            fhem("deleteattr $name MSwitch_Ignore_Types");

            delete $hash->{MSwitch_Eventsave};
            delete $hash->{NOTIFYDEV};
            delete $hash->{NTFY_ORDER};

            my $delete = ".Trigger_device";
			
            delete $hash->{READINGS}{$delete};
           # delete( $hash->{MSwitch_IncommingHandle} );
            delete $hash->{READINGS}{EVENT};
            delete $hash->{READINGS}{EVTFULL};
            delete $hash->{READINGS}{EVTPART1};
            delete $hash->{READINGS}{EVTPART2};
            delete $hash->{READINGS}{EVTPART3};
            delete $hash->{READINGS}{last_event};
            delete $hash->{READINGS}{last_exec_cmd};
            delete $hash->{READINGS}{last_cmd};
            delete $hash->{READINGS}{MSwitch_generate_Events};
            setDevAttrList( $name, $attrdummy );
        }

        if ($init_done) {
            $hash->{NOTIFYDEV} = 'no_trigger';
        }
        else {
            $hash->{NOTIFYDEV} = 'global';
        }
        return;
    }

############ DUMMY ohne  Selftrigger
    if ( $aName eq 'MSwitch_Mode' && ( $aVal eq 'Dummy' ) ) {
        delete $hash->{helper}{config};
        MSwitch_Delete_Delay( $hash, 'all' );
        MSwitch_Clear_timer($hash);
        $hash->{MODEL} = 'Dummy' . " " . $version;
        $hash->{DEF}   = $name;

        my $delete = ".Trigger_device";
        delete $hash->{READINGS}{$delete};
        if ($init_done) {
            fhem("deleteattr $name MSwitch_Include_Webcmds");
            fhem("deleteattr $name MSwitch_Include_MSwitchcmds");
            fhem("deleteattr $name MSwitch_Include_Devicecmds");
            fhem("deleteattr $name MSwitch_Safemode");
            fhem("deleteattr $name MSwitch_Extensions");
            fhem("deleteattr $name MSwitch_Delete_Delays");
            fhem("deleteattr $name MSwitch_Debug");
            fhem("deleteattr $name MSwitch_Eventhistory");
            fhem("deleteattr $name MSwitch_Ignore_Types");

            delete $hash->{MSwitch_Eventsave};
            delete $hash->{NTFY_ORDER};
           # delete( $hash->{MSwitch_IncommingHandle} );
            delete $hash->{READINGS}{EVENT};
            delete $hash->{READINGS}{EVTFULL};
            delete $hash->{READINGS}{EVTPART1};
            delete $hash->{READINGS}{EVTPART2};
            delete $hash->{READINGS}{EVTPART3};
            delete $hash->{READINGS}{last_event};
            delete $hash->{READINGS}{last_exec_cmd};
            delete $hash->{READINGS}{last_cmd};
            delete $hash->{READINGS}{MSwitch_generate_Events};

            if ( AttrVal( $name, 'MSwitch_Selftrigger_always', 0 ) > 0 ) {
                setDevAttrList( $name, $attractivedummy );
            }
            else {
                setDevAttrList( $name, $attrdummy );
            }

            if ($init_done) {
                $hash->{NOTIFYDEV} = 'no_trigger';
            }
            else {
                $hash->{NOTIFYDEV} = 'global';
            }
        }
        return;
    }

############### Notify
    if ( $aName eq 'MSwitch_Mode' && $aVal eq 'Notify' ) {
        $hash->{MODEL} = 'Notify' . " " . $version;
        my $cs = "setstate $name active";
        my $errors = AnalyzeCommandChain( undef, $cs );
        if ( defined($errors) ) {
            MSwitch_LOG( $name, 1,"$name MSwitch_Notify: Fehler bei Befehlsausführung $errors -> Comand: $_ ". __LINE__ );
        }
        setDevAttrList( $name, $attrresetlist );
        $hash->{MODEL} = 'Notify' . " " . $version;
        setDevAttrList( $name, $attrresetlist );
        if ($init_done) {
            if ( ReadingsVal( $name, '.Trigger_device', '' ) ne '' ) {
                $hash->{NOTIFYDEV} =
                  ReadingsVal( $name, '.Trigger_device', '' );
            }
            else {
                $hash->{NOTIFYDEV} = 'no_trigger';
            }
        }
        else {
            $hash->{NOTIFYDEV} = 'global';
        }
    }

## ATTR DELETE FUNKTOIONEN

    if ( $cmd eq 'del' ) {
		
		my $testarg = $aName;	
		if ( $testarg eq 'MSwitch_lastState' ) {
			
		delete $data{MSwitch}{$name}{lastStates};
		fhem("deletereading $name lastState_.*");
	}
	
	
		if ( $testarg eq 'MSwitch_generate_Events_selected' ) {
		delete $hash->{helper}{selectedevents};
		}

        if ( $testarg eq 'MSwitch_Device_Groups' ){
            delete $data{MSwitch}{$name}{groups};
            fhem("deletereading $name MSGroup_.*");
            return;
        }

        if ( $testarg eq 'MSwitch_Statistic' ) {
            delete $hash->{helper}{statistics};
            delete $hash->{helper}{statistics}{notifyloop_incomming_names};
        }

        if ( $testarg eq 'MSwitch_Readings' ) {
            my $keyhash = $data{MSwitch}{$name}{Readings};
            for my $reading ( keys %$keyhash ) {
                my ( $delete, $notused ) = split( /\:/, $reading );
                delete $data{MSwitch}{$name}{Readings}{$delete};
                delete $hash->{READINGS}{$reading};
            }
            return;
        }

        if ( $testarg eq 'MSwitch_EventMap' ) {
            delete $hash->{READINGS}{EVENT_ORG};
            delete $data{MSwitch}{$name}{Eventmap};
            return;
        }

        if ( $testarg eq 'disable' ) {
            MSwitch_Delete_Delay( $hash, "all" );
            MSwitch_Clear_timer($hash);
            delete $hash->{helper}{savemodeblock};
            delete $hash->{READINGS}{Safemode};
            MSwitch_Createtimer($hash);
            if ( ReadingsVal( $name, '.Trigger_device', 'no_trigger' ) ne
                'no_trigger'
                and ReadingsVal( $name, '.Trigger_device', 'no_trigger' ) ne
                "MSwitch_Self" ){
                $hash->{NOTIFYDEV} =
                  ReadingsVal( $name, '.Trigger_device', 'no_trigger' );
            }

            if ( $init_done == 1
                and ReadingsVal( $name, '.Trigger_device', 'no_trigger' ) eq
                "MSwitch_Self" ){
                $hash->{NOTIFYDEV} = $name;
            }
            return;
        }

        if ( $testarg eq 'MSwitch_SysExtension' ) {
            delete $data{MSwitch}{$name}{activeWidgets};
            return;
        }

        if ( $testarg eq 'MSwitch_Reset_EVT_CMD1_COUNT' ) {
            delete $hash->{READINGS}{EVT_CMD1_COUNT};
            return;
        }

        if ( $testarg eq 'MSwitch_Reset_EVT_CMD2_COUNT' ) {
            delete $hash->{READINGS}{EVT_CMD2_COUNT};
            return;
        }

        if ( $testarg eq 'MSwitch_DeleteCMDs' ) {
            delete $data{MSwitch}{devicecmds1};
            delete $data{MSwitch}{last_devicecmd_save};
            return;
        }
    }
    return;
}

####################
sub MSwitch_Delete($$) {
    my ( $hash, $name ) = @_;
    MSwitch_Delete_Delay( $hash, $name );
    MSwitch_DeleteRepeats($hash);
    RemoveInternalTimer($hash);
    MSwitch_Clear_timer($hash);
    RemoveInternalTimer($hash);
    delete $modules{MSwitch}{defptr}{$name};
    return;
}
####################

sub MSwitch_Undef($$) {
    my ( $hash, $name ) = @_;
    MSwitch_Delete_Delay( $hash, $name );
    MSwitch_DeleteRepeats($hash);
    MSwitch_Clear_timer($hash);
    RemoveInternalTimer($hash);
    delete $modules{MSwitch}{defptr}{$name};
    return;
}
####################
sub MSwitch_Check_AVG($@) {
    my ( $hash, $name ) = @_;
    my @avg = split( /,/, AttrVal( $name, "MSwitch_Func_AVG", 'undef' ) );
    my $showevents = AttrVal( $name, "MSwitch_generate_Events", 0 );
    if ( AttrVal( $name, 'MSwitch_Debug', '0' ) ne "0" ) { $showevents = 1 }
	AVG: for my $aktavg (@avg) {
        my ( $aktname, $aktwert, $reading ) = split( /->/, $aktavg );
        my $aktevent = $hash->{helper}{evtparts}{evtpart2};
        next AVG if $aktname ne $aktevent;
        my $history   = $hash->{helper}{eventhistory}{$aktname};
        my @checkwert = split( / /, $history );
        my $sum       = 0;
        for ( my $i = 0 ; $i < $aktwert ; $i++ ) {
            if ( !defined $checkwert[$i] ) { $checkwert[$i] = 0; }
            $sum = $sum + $checkwert[$i];
        }
        my $mittelwert = $sum / $aktwert;
		
		MSwitch_checkselectedevent( $hash, $mittelwert );
		$showevents = MSwitch_checkselectedevent( $hash, $reading );

        readingsSingleUpdate( $hash, $reading, $mittelwert, $showevents );
    }
    return;
}
#################################
sub MSwitch_Check_TEND($@) {
    my ( $hash, $name ) = @_;
    my @tend = split( /,/, AttrVal( $name, "MSwitch_Func_TEND", 'undef' ) );
    my $showevents = AttrVal( $name, "MSwitch_generate_Events", 0 );
    if ( AttrVal( $name, 'MSwitch_Debug', '0' ) ne "0" ) { $showevents = 1 }
  TEND: for my $akttend (@tend) {
        my ( $aktname, $aktwert, $alert, $reading, $maxcheck ) =
          split( /->/, $akttend );
        if ( !defined $maxcheck ) { $maxcheck = 0; }
        my $lastreading =
          ReadingsVal( $name, $reading . '_change', 'no_change' );
        my $aktevent = $hash->{helper}{evtparts}{evtpart2};
        next TEND if $aktname ne $aktevent;
        my $anzahl  = $aktwert;      # anzahl der getesteten events aus historia
        my $anzahl1 = $aktwert * 2;  # anzahl der getesteten events aus historia
        my $history = $hash->{helper}{eventhistory}{$aktname};
        my @checkwert = split( / /, $history );
        next TEND if @checkwert < $anzahl1;
        my $wert1 = 0;
        my $wert2 = 0;
        my $count = 0;

        for (@checkwert) {
            last if $count >= $anzahl1;
            $wert1 = $wert1 + $_ if $count < $anzahl;
            $wert2 = $wert2 + $_ if $count >= $anzahl;
            $count++;
        }

        $wert1 = $wert1 / $anzahl;
        $wert2 = $wert2 / $anzahl;
        my $tendenzwert        = $wert1 - $wert2;
        my $tendenzwertabsolut = abs($tendenzwert);
        my $direction          = "no_change";
        if ( $tendenzwert < 0 ) {
            $direction = "down";
        }
        if ( $tendenzwert > 0 ) {
            $direction = "up";
        }

        #############################################################
        #prüfe einzelwert
        if ( $tendenzwertabsolut >= $alert && $direction ne $lastreading ) {

            # änderung erkannt
			
			$showevents = MSwitch_checkselectedevent( $hash, $reading . "_change" );
            readingsSingleUpdate( $hash, $reading . '_change',
                'changed', $showevents );
			$showevents = MSwitch_checkselectedevent( $hash, $reading . "_direction_tendenz" );	
            readingsSingleUpdate( $hash, $reading . '_direction_tendenz',
                $direction, $showevents );
			$showevents = MSwitch_checkselectedevent( $hash, $reading . "_direction_real" );		
            readingsSingleUpdate( $hash, $reading . '_direction_real',
                $direction, $showevents );
			$showevents = MSwitch_checkselectedevent( $hash, $reading . "_direction_value" );		
	
            readingsSingleUpdate( $hash, $reading . '_direction_value',
                $tendenzwert, $showevents );

            # setze max/min wert auf aktuellen wert wenn geschaltet
			
			$showevents = MSwitch_checkselectedevent( $hash, $reading . "_max" );		
            readingsSingleUpdate( $hash, "." . $reading . '_max', $wert1, $showevents );
			$showevents = MSwitch_checkselectedevent( $hash, $reading . "_min" );		
            readingsSingleUpdate( $hash, "." . $reading . '_min', $wert1, $showevents );
            next TEND;
        }

        ######################
        # prüfe maximalwert
        if ( $maxcheck > 0 ) {
            my $max = ReadingsVal( $name, "." . $reading . '_max', 'undef' );
            my $min = ReadingsVal( $name, "." . $reading . '_min', 'undef' );

            #init readings für max/min
				
			$showevents = MSwitch_checkselectedevent( $hash, $reading . "_max" );
            readingsSingleUpdate( $hash, "." . $reading . '_max', $wert1, $showevents )
              if $max eq "undef";
			  $showevents = MSwitch_checkselectedevent( $hash, $reading . "_min" );
            readingsSingleUpdate( $hash, "." . $reading . '_min', $wert1, $showevents )
              if $min eq "undef";
			  
            $max = $wert1 if $max eq "undef";
            $min = $wert1 if $min eq "undef";
            ###
            if ( $wert1 > $max ) {
				$showevents = MSwitch_checkselectedevent( $hash, $reading . "_max" );
                readingsSingleUpdate( $hash, "." . $reading . '_max',
                    $wert1, $showevents );
            }
            if ( $wert1 < $min ) {
				$showevents = MSwitch_checkselectedevent( $hash, $reading . "_min" );
                readingsSingleUpdate( $hash, "." . $reading . '_min',
                    $wert1, $showevents );
            }

            # real fallend setze vergleichswert auf grössten realwert
            # real steigend setze vergleichswert auf kleinsten realwert
            # wenn überhaupt definiert
            # wert2 muss angepasst werden wenn .....

            if ( $direction eq "down" ) {
                $wert2 = $max if $max > $wert2;
            }
            if ( $direction eq "up" ) {
                $wert2 = $min if $min < $wert2;
            }
            $tendenzwert        = $wert1 - $wert2;
            $tendenzwertabsolut = abs($tendenzwert);
            $direction          = "no_change";
            if ( $tendenzwert < 0 ) {
                $direction = "down";
            }
            if ( $tendenzwert > 0 ) {
                $direction = "up";
            }

            if ( $tendenzwertabsolut >= $alert && $direction ne $lastreading ) {

                # änderung erkannt
				
				$showevents = MSwitch_checkselectedevent( $hash, $reading . '_change');
                readingsSingleUpdate( $hash, $reading . '_change', 'changed', $showevents );
				$showevents = MSwitch_checkselectedevent( $hash, $reading . '_direction_tendenz');
                readingsSingleUpdate( $hash, $reading . '_direction_tendenz', $direction, $showevents );
				$showevents = MSwitch_checkselectedevent( $hash, $reading . '_direction_real');
                readingsSingleUpdate( $hash, $reading . '_direction_real',$direction, $showevents );
				$showevents = MSwitch_checkselectedevent( $hash, $reading . '_direction_value');
                readingsSingleUpdate( $hash, $reading . '_direction_value', $tendenzwert, $showevents );
                # setze max/min wert auf aktuellen wert wenn geschaltet
                readingsSingleUpdate( $hash, "." . $reading . '_max',$wert1, 0 );
                readingsSingleUpdate( $hash, "." . $reading . '_min', $wert1, 0 );
                next TEND;
            }
        }

        ########################
        if ( $tendenzwertabsolut < $alert ) {

            # keine änderung / kein alarm
			$showevents = MSwitch_checkselectedevent( $hash, $reading . '_direction_change');

            readingsSingleUpdate( $hash, $reading . '_change',
                'no_change', $showevents );
				
			$showevents = MSwitch_checkselectedevent( $hash, $reading . '_direction_real');
	
            readingsSingleUpdate( $hash, $reading . '_direction_real',
                $direction, $showevents );
				
			$showevents = MSwitch_checkselectedevent( $hash, $reading . '_direction_value');

            readingsSingleUpdate( $hash, $reading . '_direction_value',
                $tendenzwert, $showevents );
        }
    }
    return;
}
###############################
sub MSwitch_Check_DIFF($@) {
    my ( $hash, $name ) = @_;
    my @diff = split( /,/, AttrVal( $name, "MSwitch_Func_DIFF", 'undef' ) );
    my $showevents = AttrVal( $name, "MSwitch_generate_Events", 0 );
    if ( AttrVal( $name, 'MSwitch_Debug', '0' ) ne "0" ) { $showevents = 1 }
  DIFF: for my $aktavg (@diff) {
        my ( $aktname, $aktwert, $reading ) = split( /->/, $aktavg );
        my $aktevent = $hash->{helper}{evtparts}{evtpart2};
        next DIFF if $aktname ne $aktevent;
        my $vergloperand = $aktwert;
        my $history      = $hash->{helper}{eventhistory}{$aktname};
        my @checkwert = split( / /, $history );
        my $index = $vergloperand;
        next if !defined $checkwert[$index];
        my $diff = ( $checkwert[0] - $checkwert[$index] );
		
		$showevents = MSwitch_checkselectedevent( $hash, $reading );
        readingsSingleUpdate( $hash, $reading, $diff, $showevents );
    }
    return;
}

###############################

sub MSwitch_Initcheck() {

    # prüfe debug
    my $startmessage = "";
    my @debugging_devices =
      devspec2array("TYPE=MSwitch:FILTER=MSwitch_Debug=2||3");
    my @restore_devices = devspec2array("TYPE=MSwitch");

    $startmessage .=
        "     -> Es sind "
      . @restore_devices
      . " Mswitchdefinitionen vorhanden, teste Definitionen... \n";

    if ( @debugging_devices > 0 ) {
        $startmessage .=
"!!!  -> Erhoehte Systembelastung festgestellt, folgende Geraete befinden sich im Debugmode 2 oder 3: \n";
        for my $name (@debugging_devices) {
            $startmessage .= "     ->    $name \n";
        }
        $startmessage .=
"     -> Die empfohlene Einstellung im Normalbetrieb lautet MSwitch_Debug 0 oder 1  \n";
    }
    $data{MSwitch}{warning}{debug} = "Debug_Warning";
    $startmessage .= "     -> initializing MSwitch-Devices ready \n";
    MSwitch_LOG( "MSwitch", 5,"Messages collected while initializing MSwitch-Devices:\n$startmessage"
    );
    $data{MSwitch}{startmessage} .= $startmessage;
    return;
}

################################

sub MSwitch_setdata(@) {

    my ( $hash, $name ) = @_;
    my $setdatahash = $data{MSwitch}{$name}{setdata};
    my $showevents = AttrVal( $name, "MSwitch_generate_Events", 0 );
	
	
	
	# updateänderung
	
    readingsBeginUpdate($hash);
    for my $key ( keys %$setdatahash ) {
		$showevents = MSwitch_checkselectedevent( $hash, $key, );
		readingsBulkUpdate( $hash, $key, $data{MSwitch}{$name}{setdata}{$key} ,$showevents);
    }
	
	readingsEndUpdate( $hash, 1 );
    delete $data{MSwitch}{$name}{setdata};
    return;
}

################################

sub MSwitch_Notify($$) {
    my $testtoggle = '';
    my ( $own_hash, $dev_hash ) = @_;
    my $ownName = $own_hash->{NAME};    # own name / hash
    my $devName;
    $devName = $dev_hash->{NAME};
    my $devType   = $dev_hash->{TYPE};
    my $events    = deviceEvents( $dev_hash, 1 );
    my $statistic = 0;

    return if !$devName;

    delete $data{MSwitch}{$ownName}{setdata};

    if ( exists $data{MSwitch}{runningbackup}
        && $data{MSwitch}{runningbackup} eq "ja" )
    {
        return;
    }

    if ( AttrVal( $ownName, 'MSwitch_Statistic', "0" ) == 1 ) { $statistic = 1 }

    if ( grep( m/EVENT|EVTFULL|writelog|last_exec_cmd|EVTPART.*/, @{$events} ) )
    {
        MSwitch_LOG( $ownName, 5, "hard exit ..." );
        MSwitch_LOG( $ownName, 5, "$ownName - $devName " );
        MSwitch_LOG( $ownName, 5, " - @{$events}" );
        return;
    }

### checke auf aktive wizard
    if ( exists $own_hash->{helper}{mode}
        and $own_hash->{helper}{mode} eq "absorb" )
    {
        if (
            time > $own_hash->{helper}{modesince} +
            $wizardreset )    # time bis wizardreset
        {
            delete $own_hash->{helper}{mode};
            delete $own_hash->{helper}{modesince};
            delete $own_hash->{NOTIFYDEV};
            delete $own_hash->{READINGS};
            readingsBeginUpdate($own_hash);
            readingsBulkUpdate( $own_hash, ".Device_Events", "no_trigger", 0 );
            readingsBulkUpdate( $own_hash, ".Trigger_cmd_off", "no_trigger",0 );
            readingsBulkUpdate( $own_hash, ".Trigger_cmd_on", "no_trigger", 0 );
            readingsBulkUpdate( $own_hash, ".Trigger_off",    "no_trigger", 0 );
            readingsBulkUpdate( $own_hash, ".Trigger_on",     "no_trigger", 0 );
            readingsBulkUpdate( $own_hash, ".Trigger_device", "no_trigger", 0 );
            readingsBulkUpdate( $own_hash, ".Trigger_log",    "off",        0 );
            readingsBulkUpdate( $own_hash, ".V_Check",        $vupdate,     0 );
            readingsBulkUpdate( $own_hash, ".First_init",     'done' );
            readingsEndUpdate( $own_hash, 0 );
            return;
        }

        my @eventscopy = ( @{$events} );
        my @newarray;

        for my $event (@eventscopy) {
            $event =~ s/ //g;
            $event = $devName . ":" . $event;
            push( @newarray, $event );
        }
        my $eventcopy = join( " ", @newarray );
		my $showevents = MSwitch_checkselectedevent( $own_hash, "EVENTCONF" );		
        readingsSingleUpdate( $own_hash, "EVENTCONF", "$eventcopy", $showevents );
        return;
    }

    # ende wenn wizard aktiv
###############################
    # prüfe debugmodes 	meldungen absetzen
    if ( !exists $data{MSwitch}{warning}{debug} ) {
        MSwitch_Initcheck();
    }
###############################

    # jede aktion für eigenes debug abbrechen
    if ( $devName eq $ownName && grep( m/.*Debug|clearlog.*/, @{$events} ) ) {
        return;
    }

    # events blocken wenn datensatz unvollständig
    if ( ReadingsVal( $ownName, '.First_init', 'undef' ) ne 'done' ) {
        return;
    }

    # setze devicename auf Logfile, wenn LogNotify aktiv
    if (   $own_hash->{helper}{testevent_device}
        && $own_hash->{helper}{testevent_device} eq 'Logfile' )
    {
        $devName = 'Logfile';
    }

    my $trigevent      = '';
    my $execids        = "0";
    my $foundcmd1      = 0;
    my $foundcmd2      = 0;
    my $foundcmdbridge = 0;
    my $activecount    = 0;
    my $anzahl;
    my $mswait = AttrVal( $ownName, "MSwitch_Wait", 0 );

	if ( $mswait =~ m/\[(.*)\:(.*)\]/ ) 
	{
		$mswait = MSwitch_check_setmagic_i( $own_hash, $mswait );
	}
    my $showevents = AttrVal( $ownName, "MSwitch_generate_Events", 0 );
    if ( AttrVal( $ownName, 'MSwitch_Debug', '0' ) ne "0" ) { $showevents = 1 }

    my $evhistory = AttrVal( $ownName, "MSwitch_Eventhistory",         10 );
    my $resetcmd1 = AttrVal( $ownName, "MSwitch_Reset_EVT_CMD1_COUNT", 0 );
    my $resetcmd2 = AttrVal( $ownName, "MSwitch_Reset_EVT_CMD2_COUNT", 0 );
    my $devicemode = AttrVal( $ownName, 'MSwitch_Mode',  'Notify' );
    my $debugmode  = AttrVal( $ownName, 'MSwitch_Debug', "0" );
    my $startdelay = AttrVal( $ownName, 'MSwitch_Startdelay', $standartstartdelay );
    my $attrrandomnumber = AttrVal( $ownName, 'MSwitch_RandomNumber', '' );
    my $incommingdevice = '';
    my $triggerdevice = ReadingsVal( $ownName, '.Trigger_device', '' );    # Triggerdevice
    my @cmdarray;
    my @cmdarray1;    # enthält auszuführende befehle nach conditiontest
    my $sequenztime = AttrVal( $ownName, 'MSwitch_Sequenz_time', 5 );
    my $triggerlog       = ReadingsVal( $ownName, '.Trigger_log',       'off' );
    my $triggeron        = ReadingsVal( $ownName, '.Trigger_on',        '' );
    my $triggeroff       = ReadingsVal( $ownName, '.Trigger_off',       '' );
    my $triggercmdon     = ReadingsVal( $ownName, '.Trigger_cmd_on',    '' );
    my $triggercmdoff    = ReadingsVal( $ownName, '.Trigger_cmd_off',   '' );	
	my $triggercondition = MSwitch_Load_Tcond($own_hash);
    my $set       = "noset";
    my $eventcopy = "";
    my @eventscopy;
    MSwitch_del_savedcmds($own_hash);

    # aktualisiere statecounter

    if ( $devicemode ne "Notify" ) {
        my $oldstate = ReadingsVal( $ownName, "state", 'undef' );
        my $virtcmd = $oldstate;
        MSwitch_Set_Statecounter( $ownName, $oldstate, $virtcmd );
    }

    # nur abfragen für eigenes Notify

    if (   $init_done
        && $devName eq "global"
        && grep( m/^MODIFIED $ownName$/, @{$events} ) )
    {
        # reaktion auf eigenes notify start / define / modify
        my $timecond = gettimeofday() + 1;
        InternalTimer( $timecond, "MSwitch_LoadHelper", $own_hash );

    }

    if (   $init_done
        && $devName eq "global"
        && grep( m/^DEFINED $ownName$/, @{$events} ) )
    {
        # reaktion auf eigenes notify start / define / modify
        my $timecond = gettimeofday() + 1;
        InternalTimer( $timecond, "MSwitch_LoadHelper", $own_hash );
    }
############################################
    if ( $devName eq "global"
        && grep( m/^INITIALIZED|REREADCFG$/, @{$events} ) )
    {
        # reaktion auf eigenes notify start / define / modify
        # setze globale einstellungen
        if ( ReadingsVal( $ownName, '.msconfig', 0 ) eq "1" ) {
            $configdevice = $ownName;
        }

        # versionscheck
        if ( ReadingsVal( $ownName, '.V_Check', $vupdate ) ne $vupdate ) {
            my $ver = ReadingsVal( $ownName, '.V_Check', '' );
            MSwitch_LOG( $ownName, 1,"$ownName -> Event blockiert, NOTIFYDEV deaktiviert - Versionskonflikt L:" . __LINE__ );
            $own_hash->{NOTIFYDEV} = 'no_trigger';
        }
        MSwitch_LoadHelper($own_hash);
    }

# nur abfragen für eigenes Notify ENDE
#########################################
# Return without any further action if the module is disabled

    return "" if ( IsDisabled($ownName) );
    if ( $init_done != 1 ) {
        return;
    }
    $own_hash->{helper}{statistics}{starttime} = time
    if !exists $own_hash->{helper}{statistics}{starttime};

    # abbruch wenn selbsttrigger nicht aktiv
    if ( AttrVal( $ownName, "MSwitch_Selftrigger_always", 0 ) == 0 ) {
        #abbruch wenn kein trigger angegeben
        return
          if ( ReadingsVal( $ownName, ".Trigger_device", "no_trigger" ) eq
            'no_trigger' );
        return
          if ( !$own_hash->{NOTIFYDEV}
            && ReadingsVal( $ownName, '.Trigger_device', 'no_trigger' ) ne
            "all_events" );

        #abbruch wenn GLOBAL und eigenes device
        return
          if ( ReadingsVal( $ownName, ".Trigger_device", "no_trigger" ) eq
            "all_events" and $ownName eq $devName );
    }
######################################

    # startverzögerung abwarten
    my $diff = int(time) - $fhem_started;
    if ( $diff < $startdelay && $startdelay > 0 ) {
        $own_hash->{helper}{statistics}{notifyloop_startdelay_blocked}++
          if $statistic == 1;    #statistik

        MSwitch_LOG( $ownName, 6,"-> Event blockiert - Startverzögerung $diff " );
        return;
    }
	
	
############################

    if ( $statistic == 1 ) {
        $own_hash->{helper}{statistics}{notifyloop_incomming}++;
        $own_hash->{helper}{statistics}{notifyloop_incomming_names}{$devName}++;
        $own_hash->{helper}{statistics}{notifyloop_incomming_types}{$devType}++;
        my $starttime = $own_hash->{helper}{statistics}{starttime};
        my $akttime   = time;

        if ( $akttime - ( $starttime + 60 ) < 0 ) {
            $own_hash->{helper}{statistics}{notifyloop_incomming_firstminute}++;
        }
    }

#############################
    # test wait attribut
    if ( ReadingsVal( $ownName, "waiting", '0' ) > time ) {
        MSwitch_LOG( $ownName, 6, "-> Event blockiert - Wait gesetzt " . ReadingsVal( $ownName, "waiting", '0' ) . " " );
        # teste auf attr waiting verlesse wenn gesetzt
        $own_hash->{helper}{statistics}{notifyloop_wait_blocked}++
          if $statistic == 1;    #statistik
        return "";
    }
    else {
        delete $own_hash->{READINGS}{waiting};
    }
############################  notifyloop_firsttest_passed

    MSwitch_Safemode($own_hash);
    # abbruch wenn nicht logfile
    if ( !$events && $own_hash->{helper}{testevent_device} ne 'Logfile' ) {
        return;
    }

################# ggf umsetzen - nach akzeptierten events
    if ( $attrrandomnumber ne '' ) {
        # create randomnumber wenn attr an
        MSwitch_Createnumber1($own_hash);
    }

#######################################

    if ( $devicemode eq "Notify" ) {
        # passt triggerfelder an attr an
        $triggeron  = 'no_trigger';
        $triggeroff = 'no_trigger';
    }

    if ( $devicemode eq "Toggle" ) {
        # passt triggerfelder an attr an
        $triggeroff    = 'no_trigger';
        $triggercmdon  = 'no_trigger';
        $triggercmdoff = 'no_trigger';
    }

## notify für eigenes device
## übernahme event und device aus der testeventfunktion

    if ( defined( $own_hash->{helper}{testevent_event} ) ) {
        @eventscopy = "$own_hash->{helper}{testevent_event}";
    }
    else {
        @eventscopy = ( @{$events} );
    }
	
###################################
### lösche cmd counter

    if ( $resetcmd1 > 0
        && ReadingsVal( $ownName, 'EVT_CMD1_COUNT', '0' ) >= $resetcmd1 )
    {
		
		$showevents = MSwitch_checkselectedevent( $own_hash, "EVT_CMD1_COUNT" );		
        readingsSingleUpdate( $own_hash, "EVT_CMD1_COUNT", 0, $showevents );
    }
    if ( $resetcmd2 > 0
        && ReadingsVal( $ownName, 'EVT_CMD2_COUNT', '0' ) >= $resetcmd1 )
    {
		$showevents = MSwitch_checkselectedevent( $own_hash, "EVT_CMD2_COUNT" );		
        readingsSingleUpdate( $own_hash, "EVT_CMD2_COUNT", 0, $showevents );
    }
	
#####################
#### alte sequenzen löschen

    my $sequenzarrayfull = AttrVal( $ownName, 'MSwitch_Sequenz', 'undef' );
    my @sequenzall = split( /\//, $sequenzarrayfull );
    my @sequenzarrayfull = split( / /, $sequenzarrayfull );
    $sequenzarrayfull =~ s/\// /g;
    my @sequenzarray;

    if ( $sequenzarrayfull ne "undef" ) {
        my @sequenzarray;
        my $sequenz;
        my $x = 0;

        for my $sequenz (@sequenzall) {
            $x++;
            if ( $sequenz ne "undef" ) {
                @sequenzarray = split( / /, $sequenz );
                my $sequenzanzahl = @sequenzarray;
                my $deletezeit    = time;
                my $seqhash       = $own_hash->{helper}{sequenz}{$x};
                for my $seq ( keys %$seqhash ) {
                    if ( time > ( $seq + $sequenztime ) ) {
                        delete $own_hash->{helper}{sequenz}{$x}{$seq};
                    }
                }
            }
        }
    }

##########################
# notifyloop_incomming
# EVENTMAINLOOP
##########################
# aktuelle zeit in sekunden errechnen

    my $aktsectime = localtime;
    $aktsectime =~ s/\s+/ /g;
    my ( $tday, $tmonth, $tdate, $tn, $time1 ) = split( / /, $aktsectime );
    my ( $HH, $MM, $SS ) = split( /:/, $tn );
    $aktsectime = timelocal( $SS, $MM, $HH, $tdate, $tmonth, $time1 );
	$showevents = MSwitch_checkselectedevent( $own_hash, "last_ID" );	


	readingsBeginUpdate($own_hash);
    readingsBulkUpdate( $own_hash, "last_ID","ID_0",$showevents );
    readingsEndUpdate( $own_hash, $showevents);
	
	
	
	
	
	
    $own_hash->{helper}{statistics}{notifyloop_firsttest_passed}++
      if $statistic == 1;    #statistik

  EVENT: for my $event (@eventscopy) {
        $own_hash->{helper}{statistics}{eventloop_incomming}++
        if $statistic == 1;    #statistik

        # ausstieg bei jason
        if ( $event =~ m/^.*:.\{.*\}?/ ) {
            $own_hash->{helper}{statistics}{eventloop_jason_blocked}++
              if $statistic == 1;    #statistik
            MSwitch_LOG( $ownName, 4, "$ownName:    found jason -> $event  " );
			MSwitch_LOG( $ownName, 6, "-> jsonformatierung gefunden\n-> ignoriere event -> $event  " );
            next EVENT;
        }

        if ( $event =~ m/(.*)(\{.*\})(.*)/ ) {
            my $p1   = $1;
            my $json = $2;
            my $p3   = $3;
            $json =~ s/:/[dp]/g;
            $json =~ s/\"/[dst]/g;
            $event = $p1 . $json . $p3;
        }

        $own_hash->{MSwitch_Eventsave} = 'unsaved';
        $event = "" if ( !defined($event) );
        $eventcopy = $event;
        $eventcopy =~ s/: /:/s;    # BUG  !!!!!!!!!!!!!!!!!!!!!!!!
        $event =~ s/: /:/s;

####################################

        if ( exists $own_hash->{helper}{testevent_device} ) {
            $devName = $own_hash->{helper}{testevent_device};
            delete $own_hash->{helper}{testevent_device};
            delete $own_hash->{helper}{testevent_event};
        }

        # ersetze bei global eingang ggf fehlende eeventteile
        if ( $devName eq "global" ) {
            my @eventcopytmp = split( / /, $eventcopy, 2 );
            if ( @eventcopytmp == 1 ) {
                unshift @eventcopytmp, 'global';
            }
            $eventcopy = join( ":", @eventcopytmp );
        }
        $eventcopy = "$devName:$eventcopy";

##################################################################
# eventcopy  enthätl die arbeitskopie von event : immer 3 teilg ##
##################################################################
# doppelte eigentriggerung vermeiden

        if ( AttrVal( $ownName, "MSwitch_Selftrigger_always", 0 ) > 0 ) {
            my $testevent = $eventcopy;
            my @eventtestteile = split( /:/, $testevent );

            if ( !defined $eventtestteile[2] ) { $eventtestteile[2] = ""; }
            if ( $eventtestteile[2] eq "MSwitch_Self" ) {
                next EVENT;
            }

            if ( $eventtestteile[2] eq "MSwitch_Self" ) {
                next EVENT;
            }

            if ( $eventtestteile[0] eq $ownName ) {
                next EVENT;
            }
        }
        ################################

        delete( $own_hash->{helper}{history} )
          ; # lösche historyberechnung verschieben auf nach abarbeitung conditions

# teste auf mswitch-eventmap  -> vor triggercondition
        $eventcopy = MSwitch_Eventmap( $own_hash, $ownName, $eventcopy );
        $eventcopy =~ s/\"/\\"/g;
# temporär
# setze eingehendes Event :
        delete $own_hash->{helper}{evtparts};
        delete $own_hash->{helper}{evtparts}{event};
        delete $own_hash->{helper}{aktevent};
        my @eventteile = split( /:/, $eventcopy, 3 );

#hier kann optiona eine zusammenfassung eingebaut werde ( zusammenfassung nach der 3 stelle

        if ( !defined $eventteile[0] ) { $eventteile[0] = ""; }
        if ( !defined $eventteile[1] ) { $eventteile[1] = ""; }
        if ( !defined $eventteile[2] ) { $eventteile[2] = ""; }

        $own_hash->{helper}{evtparts}{parts}    = 3;
        $own_hash->{helper}{evtparts}{device}   = $devName;
        $own_hash->{helper}{evtparts}{evtpart1} = $eventteile[0];
        $own_hash->{helper}{evtparts}{evtpart2} = $eventteile[1];
        $own_hash->{helper}{evtparts}{evtpart3} = $eventteile[2];
        $own_hash->{helper}{evtparts}{evtfull}  = $eventcopy;
        $own_hash->{helper}{evtparts}{event} =
        $eventteile[1] . ":" . $eventteile[2];
        $own_hash->{helper}{aktevent} = $eventcopy;
        $eventcopy =
        $eventteile[0] . ":" . $eventteile[1] . ":" . $eventteile[2];

# Teste auf einhaltung Triggercondition für ausführung zweig 1 und zweig 2
# kann ggf an den anfang der routine gesetzt werden ? test erforderlich
# ignoriere condition wenn seftrigger und modus == 2

# from
readingsSingleUpdate( $own_hash, "last_device_trigger", "event" , $showevents ) if AttrVal( $ownName, 'MSwitch_Mode', 'Notify' ) ne "Dummy";

$own_hash->{helper}{trigwrite}="noset";

        my $ignore = "docondition";

        if ( exists $own_hash->{helper}{selftriggermode}
            && $own_hash->{helper}{selftriggermode} == 2 )
        {
            $ignore = "ignorecondition";
        }

        if ( $triggercondition ne '' && $triggercondition ne 'no_device' && $ignore eq "docondition" ) 
		{
            $triggercondition =~ s/#\[sp\]/ /g;
	
            my $ret = MSwitch_checkcondition( $triggercondition, $ownName, $eventcopy );
            if ( $ret eq 'false' ) {
                next EVENT;
            }
        }

MSwitch_LOG( $ownName, 6, "\n-> eingehendes Event:\n$eventcopy:" );
MSwitch_LOG( $ownName, 6, "\n");


        $own_hash->{helper}{statistics}{eventloop_firstcondition_passed}++
          if $statistic == 1;    #statistik

### ab hier ist das event durch condition akzeptiert


        MSwitch_EventBulk( $own_hash, $eventcopy, '0', 'MSwitch_Notify' );
        # teste auf mswitch-reading - evtl umsetzen -> nach triggercondition
        MSwitch_Readings( $own_hash, $ownName, $eventteile[1] );

######################################
# checke eventwait:
# nur wenn attribut gesetzt
#################
#check last eventpart

        my $lastincomming = "";
        for my $line ( keys %{ $data{MSwitch}{$ownName}{eventwait} } ) {
        }
        ##################################################

        my $checklast = $eventteile[0] . ":" . $eventteile[1] . ":.*";
        my $eventsollwaitwild = $data{MSwitch}{$ownName}{eventwait}{$checklast};

        if ( defined $eventsollwaitwild && $eventsollwaitwild ne "" ) {
            $lastincomming =
              $data{MSwitch}{$ownName}{inputeventwait}{$checklast};
            if ( $lastincomming eq "" ) {
                $lastincomming = 0;
            }

            my $newdiff = $lastincomming + $eventsollwaitwild - time;
            if ( $newdiff > 0 ) {
                my $lasttime = time + $eventsollwaitwild - $lastincomming;
                next EVENT;
            }
            else {
                $data{MSwitch}{$ownName}{inputeventwait}{$checklast} = time;
            }
        }

##########################
#	check last eventpart mit bedingung

        $checklast = $eventteile[0] . ":" . $eventteile[1];

        for my $line (
            keys %{ $data{MSwitch}{$ownName}{eventwaitwild}{$checklast} } )
        {
            my $eventsollwaitwildcond =
              $data{MSwitch}{$ownName}{eventwaitwild}{$checklast}{$line};
            my $condition = $line;
            $condition =~ s/\*/$eventteile[2]/g;
            my $result = eval($condition);

            if ($result) {
                MSwitch_LOG($ownName,6,"-> CONDITION $result erfüllt ");
                ### bedingung erfüllt
                my $ersatzevent = $checklast . ":" . $line;
                $lastincomming =
                  $data{MSwitch}{$ownName}{inputeventwaitwild}{$ersatzevent};
                if ( $lastincomming eq "" ) {
                    $lastincomming = 0;
                }
                my $newdiff = $lastincomming + $eventsollwaitwildcond - time;

                if ( $newdiff > 0 ) {
                    my $lasttime =
                      time + $eventsollwaitwildcond - $lastincomming;
                    MSwitch_LOG($ownName,6,"-> Event $eventcopy wird noch $newdiff sekunden blockiert");
                    next EVENT;
                }
                else {
                    $data{MSwitch}{$ownName}{inputeventwaitwild}{$ersatzevent}
                      = time;
                }
                ### bedingung erfüllt ende
            }
        }

        ################
        # check full event
        my $eventsollwait = $data{MSwitch}{$ownName}{eventwait}{$eventcopy};
        if ( defined $eventsollwait && $eventsollwait ne "" ) {
            $lastincomming =
              $data{MSwitch}{$ownName}{inputeventwait}{$eventcopy};
            if ( $lastincomming eq "" ) {
                $lastincomming = 0;
            }

            my $newdiff = $lastincomming + $eventsollwait - time;
            if ( $newdiff > 0 ) {
                my $lasttime = time + $eventsollwait - $lastincomming;
                MSwitch_LOG($ownName,6,"-> Event $eventcopy wird noch $newdiff sekunden blockiert");
                next EVENT;
            }
            else {
                $data{MSwitch}{$ownName}{inputeventwait}{$eventcopy} = time;
            }
        }

######################################
        # sequenz
        my $x    = 0;
        my $zeit = time;

      SEQ: for my $sequenz (@sequenzall) {
            $x++;
            if ( $sequenz ne "undef" ) 
			{
                for my $test (@sequenzarrayfull) 
				{
					
					MSwitch_LOG($ownName,6,"test -> $test");
					
                    if ( $eventcopy =~ /$test/ ) 
					{
                        $own_hash->{helper}{sequenz}{$x}{$zeit} = $eventcopy;
                    }
                }
                my $seqhash    = $own_hash->{helper}{sequenz}{$x};
                my $aktsequenz = "";
                for my $seq ( sort keys %$seqhash )
				{
					MSwitch_LOG($ownName,6,"seq -> $seq");
                    $aktsequenz .= $own_hash->{helper}{sequenz}{$x}{$seq} . " ";
					MSwitch_LOG($ownName,6,"aktsequenz -> $aktsequenz");

                }
					MSwitch_LOG($ownName,6,"aktsequenzready -> $aktsequenz");

                if ( $aktsequenz =~ /$sequenz/ ) 
				{
					MSwitch_LOG($ownName,6,"FOUND SEQUENZ -> $aktsequenz - $sequenz");
					MSwitch_LOG($ownName,6,"----------------------------------------\n");
					
                    delete $own_hash->{helper}{sequenz}{$x};
					$showevents = MSwitch_checkselectedevent( $own_hash, "SEQUENCE" );
                    readingsSingleUpdate( $own_hash, "SEQUENCE", 'match', $showevents );
					$showevents = MSwitch_checkselectedevent( $own_hash, "SEQUENCE_Number" );
                    readingsSingleUpdate( $own_hash, "SEQUENCE_Number", $x, $showevents );
                    last SEQ;
                }
                else 
				{
                    if ( ReadingsVal( $ownName, "SEQUENCE", 'undef' ) eq
                        "match" )
                    {
						$showevents = MSwitch_checkselectedevent( $own_hash, "SEQUENCE" );
                        readingsSingleUpdate( $own_hash, "SEQUENCE", 'no_match', $showevents );
                    }
                    if ( ReadingsVal( $ownName, "SEQUENCE_Number", 'undef' ) ne
                        "0" )
                    {
						$showevents = MSwitch_checkselectedevent( $own_hash, "SEQUENCE_Number" );
                        readingsSingleUpdate( $own_hash, "SEQUENCE_Number", '0', $showevents );
                    }
                }
            }
        }
######################################
        # Triggerlog/Eventlog

        if ( $triggerlog eq 'on' ) {
            my $zeit = time;
            if ( $devName ne "MSwitch_Self" ) {
                if ( $triggerdevice eq "all_events" ) {
                    $own_hash->{helper}{events}{'all_events'}{$eventcopy} =
                      "on";
                }
                else {
                    $own_hash->{helper}{events}{$devName}{$eventcopy} = "on";
                }
            }
            else {
                $own_hash->{helper}{events}{MSwitch_Self}{$eventcopy} = "on";
            }
        }
        if ( $evhistory > 0 ) {
            my $zeit = time;
            $own_hash->{helper}{eventlog}{$zeit} = $eventcopy;
            my $log = $own_hash->{helper}{eventlog};
            my $x   = 0;
            my $seq;
            for $seq ( sort { $b <=> $a } keys %$log ) {
                delete( $own_hash->{helper}{eventlog}{$seq} )
                  if $x > $evhistory;
                $x++;
            }
        }

################ alle events für weitere funktionen speichern
#############################################################

        if ( $event ne '' ) {
            ### pruefe Bridge
            my ( $chbridge, $zweig, $bridge ) =
              MSwitch_checkbridge( $own_hash, $ownName, $eventcopy, );

            $own_hash->{helper}{statistics}{eventloop_bridge}++
              if $statistic == 1 && $chbridge eq "found bridge";
            if ( $chbridge eq "bridge found" ) {
                MSwitch_history(
                    $own_hash,   $ownName,   $showevents, $devName,
                    $aktsectime, $evhistory, $eventcopy
                );
                next EVENT;
            }
        }
############################################################################################################

        my $testvar = '';
        my $check   = 0;

        #test auf zweige cmd1/2 and switch MSwitch on/off
        if ( $triggeron ne 'no_trigger' ) {
            $testvar = MSwitch_checktrigger_new( $own_hash, $triggeron, 'on' );
            if ( defined $testvar && $testvar ne 'undef' ) {
                $own_hash->{helper}{statistics}{eventloop_cmd1}++
                  if $statistic == 1;    #statistik
                $set       = $testvar;
                $check     = 1;
                $foundcmd1 = 1;
                $trigevent = $eventcopy;
            }
        }

        if ( $triggeroff ne 'no_trigger' ) {
            $testvar =
              MSwitch_checktrigger_new( $own_hash, $triggeroff, 'off' );
            if ( defined $testvar && $testvar ne 'undef' ) {

                $own_hash->{helper}{statistics}{eventloop_cmd2}++
                  if $statistic == 1;    #statistik
                $set       = $testvar;
                $check     = 1;
                $foundcmd2 = 1;
                $trigevent = $eventcopy;
            }
        }

        #test auf zweige cmd1/2 and switch MSwitch on/off ENDE
        #test auf zweige cmd1/2 only
        #ergebnisse werden in  @cmdarray geschrieben

        if ( $triggercmdoff ne 'no_trigger' ) {
            $testvar =
              MSwitch_checktrigger_new( $own_hash, $triggercmdoff, 'offonly' );
            if ( defined $testvar && $testvar ne 'undef' ) {
                $data{MSwitch}{$ownName}{setdata}{last_cmd}    = "cmd_2";
                $data{MSwitch}{$ownName}{setdata}{last_switch} = "no switch";
                $own_hash->{helper}{statistics}{eventloop_cmd4}++
                  if $statistic == 1;    #statistik

                push @cmdarray, $own_hash . ',off,check,' . $eventcopy;
                $check     = 1;
                $foundcmd2 = 1;
            }
        }

        if ( $triggercmdon ne 'no_trigger' ) {
            $testvar =
              MSwitch_checktrigger_new( $own_hash, $triggercmdon, 'ononly' );
            if ( defined $testvar && $testvar ne 'undef' ) {
                $data{MSwitch}{$ownName}{setdata}{last_cmd}    = "cmd_1";
                $data{MSwitch}{$ownName}{setdata}{last_switch} = "no switch";
                $own_hash->{helper}{statistics}{eventloop_cmd3}++
                  if $statistic == 1;    
                push @cmdarray, $own_hash . ',on,check,' . $eventcopy;
                $check     = 1;
                $foundcmd1 = 1;
            }
        }

        $own_hash->{helper}{statistics}{eventignored}++
          if $statistic == 1 && $check != 1;    #statistik
        my $statevent = $eventteile[0] . ":" . $eventteile[1];
        $own_hash->{helper}{statistics}{eventloop}{unused}{$statevent}++
          if $statistic == 1 && $check != 1;    #statistik
		  
        my $timestampreading =
          AttrVal( $ownName, 'MSwitch_Eventhistory_timestamp_to_Reading', "0" );

#notifyloop_incomming_names:
### prüfen
# speichert 20 events ab zur weiterne funktion ( funktionen )
# ändern auf bedarfschaltung   ,$own_hash->{helper}{evtparts}
# wenn der wert nur zahlen enthätl

        if ( $check == '1' ) {
            MSwitch_history(
                $own_hash,   $ownName,   $showevents, $devName,
                $aktsectime, $evhistory, $eventcopy
            );
        }

############################################################################

        #Newfunction
        #Function AVG
        if ( AttrVal( $ownName, "MSwitch_Func_AVG", 'undef' ) ne 'undef' ) {
            MSwitch_Check_AVG( $own_hash, $ownName );
        }

        #Function DIFF
        if ( AttrVal( $ownName, "MSwitch_Func_DIFF", 'undef' ) ne 'undef' ) {
            MSwitch_Check_DIFF( $own_hash, $ownName );
        }

        #Function TEND
        if ( AttrVal( $ownName, "MSwitch_Func_TEND", 'undef' ) ne 'undef' ) {
            MSwitch_Check_TEND( $own_hash, $ownName );
        }

######################################
        #test auf zweige cmd1/2 only ENDE

        $anzahl = @cmdarray;
       # $own_hash->{MSwitch_IncommingHandle} = 'fromnotify' if $devicemode ne "Dummy";

        if ( $devicemode eq "Notify" and $activecount == 0 ) {
            # reading activity aktualisieren
            $activecount = 1;
        }

        if ( $devicemode eq "Toggle" && $set eq 'on' ) {
            # umschalten des devices nur im togglemode
            my $cmd = '';
            my $statetest = ReadingsVal( $ownName, 'state', 'on' );
            $cmd = "set $ownName off" if $statetest eq 'on';
            $cmd = "set $ownName on"  if $statetest eq 'off';

            if ( $debugmode ne '2' ) {
                my $errors = AnalyzeCommandChain( undef, $cmd );
                if ( defined($errors) ) {
                    MSwitch_LOG( $ownName, 1,
"$ownName MSwitch_Notify: Fehler bei Befehlsausführung $errors -> Comand: $_ "
                          . __LINE__ );
						  
					MSwitch_LOG( $ownName, 6,
"-> Fehler bei Befehlsausführung $errors -> Comand: $_ "
                          . __LINE__ );	  
						  
                }
            }
            MSwitch_setdata( $own_hash, $ownName );
			$own_hash->{helper}{trigwrite}="set";
            return;
        }

    }

#################################################
    # abfrage und setzten von blocking
    # schalte blocking an , wenn anzahl grösser 0 und MSwitch_Wait gesetzt

    if ( ( $foundcmd1 eq "1" || $foundcmd2 eq "1" ) && $mswait > 0 ) {
        MSwitch_LOG( $ownName, 6, "-> Wait auf $mswait gesetzt");
        $data{MSwitch}{$ownName}{setdata}{waiting} = ( time + $mswait );
    }

    # abfrage und setzten von blocking ENDE
#################################################
    # CMD Counter setzen

    if ( $foundcmd1 eq "1"
        && AttrVal( $ownName, "MSwitch_Reset_EVT_CMD1_COUNT", 'undef' ) ne
        'undef' )
    {
        my $inhalt = ReadingsVal( $ownName, 'EVT_CMD1_COUNT', '0' );
        if ( $resetcmd1 == 0 ) {
            $inhalt++;
            $data{MSwitch}{$ownName}{setdata}{EVT_CMD1_COUNT} = $inhalt;

        }
        elsif ( $resetcmd1 > 0 && $inhalt < $resetcmd1 ) {
            $inhalt++;
			$showevents = MSwitch_checkselectedevent( $own_hash, "EVT_CMD1_COUNT" );
            readingsSingleUpdate( $own_hash, "EVT_CMD1_COUNT", $inhalt,$showevents );
            $data{MSwitch}{$ownName}{setdata}{EVT_CMD1_COUNT} = $inhalt;
        }
    }

    if ( $foundcmd2 eq "1"
        && AttrVal( $ownName, "MSwitch_Reset_EVT_CMD2_COUNT", 'undef' ) ne
        'undef' )
    {
        my $inhalt = ReadingsVal( $ownName, 'EVT_CMD2_COUNT', '0' );
        if ( $resetcmd2 == 0 ) {
            $inhalt++;
            $data{MSwitch}{$ownName}{setdata}{EVT_CMD2_COUNT} = $inhalt;
        }
        elsif ( $resetcmd2 > 0 && $inhalt < $resetcmd2 ) {
            $inhalt++;
			$showevents = MSwitch_checkselectedevent( $own_hash, "EVT_CMD2_COUNT" );
            readingsSingleUpdate( $own_hash, "EVT_CMD2_COUNT", $inhalt,$showevents );
            $data{MSwitch}{$ownName}{setdata}{EVT_CMD2_COUNT} = $inhalt;
        }
    }

# CMD Counter setzen ENDE
#################################################
#ausführen aller cmds in @cmdarray nach triggertest aber vor conditiontest
#my @cmdarray1;	#enthält auszuführende befehle nach conditiontest
#schaltet zweig 3 und 4

    # ACHTUNG
    if ( $anzahl && $anzahl != 0 ) {

        MSwitch_LOG( $ownName, 6, "-> $anzahl auszuführende Befehle gefunden");
        #aberabeite aller befehlssätze in cmdarray

      LOOP31: for (@cmdarray) {
            my $test = $_;
		    MSwitch_LOG( $ownName, 6, "    - $test");
            if ( $_ eq 'undef' ) { next LOOP31; }
            my ( $ar1, $ar2, $ar3, $ar4 ) = split( /,/, $test );
            if ( !defined $ar2 ) { $ar2 = ''; }
            if ( $ar2 eq '' ) {
                next LOOP31;
            }
            my $returncmd = 'undef';
			$returncmd = MSwitch_Exec_Notif( $own_hash, $ar2, $ar3, $ar4, $execids );

            if ( defined $returncmd && $returncmd ne 'undef' ) {
                # datensatz nur in cmdarray1 übernehme wenn
                chop $returncmd;    #CHANGE
                push( @cmdarray1, $returncmd );
            }
        }

        my $befehlssatz = join( ',', @cmdarray1 );
        for ( split( /,/, $befehlssatz ) ) {
            my $ecec = $_;
            if ( !$ecec =~ m/set (.*)(MSwitchtoggle)(.*)/ ) {
                if ( $attrrandomnumber ne '' ) {
                    MSwitch_Createnumber($own_hash);
                }

                if ( $debugmode ne '2' ) {
                     MSwitch_LOG( $ownName, 6,"Befehlsausführung:\n$_ ");
                    my $errors = AnalyzeCommandChain( undef, $_ );
                    if ( defined($errors) ) {
                         MSwitch_LOG( $ownName, 1,"$ownName MSwitch_Notify: Fehler bei Befehlsausführung $errors -> Comand: $_ " . __LINE__ );
                         MSwitch_LOG( $ownName, 6,"-> Fehler bei Befehlsausführung $errors -> Comand: $_ ");

				   }
                }

                if ( length($ecec) > 100 ) {
                    $ecec = substr( $ecec, 0, 100 ) . '....';
                }

                $data{MSwitch}{$ownName}{setdata}{last_exec_cmd} = $ecec
                  if $ecec ne '';
            }
            else {
                # nothing
            }
        }
    }

    # ende loopeinzeleventtest
    # schreibe gruppe mit events
    my $selftrigger = "";
    $events = '';
    my $eventhash = $own_hash->{helper}{events}{$devName};
    if ( AttrVal( $ownName, "MSwitch_Selftrigger_always", 0 ) > 0 ) {
        $eventhash = $own_hash->{helper}{events}{MSwitch_Self};
        for my $name ( keys %$eventhash ) {
            $events .= $name . '#[tr]';
        }
    }

    if ( $triggerdevice eq "all_events" ) {
        $eventhash = $own_hash->{helper}{events}{all_events};
    }
    else {
        $eventhash = $own_hash->{helper}{events}{$devName};
    }

    for my $name ( keys %$eventhash ) {
        $events .= $name . '#[tr]';
    }
    chop($events);
    chop($events);
    chop($events);
    chop($events);
    chop($events);
    if ( $events ne "" ) {
        my $inh = ".Device_Events";
        $data{MSwitch}{$ownName}{setdata}{$inh} = $events;
    }

    # schreiben ende
    # schalte modul an/aus bei entsprechendem notify
    # teste auf condition
    if ( $set eq 'noset' ) {

        # keine MSwitch on/off incl cmd1/2 gefunden
        MSwitch_setdata( $own_hash, $ownName );
		$own_hash->{helper}{trigwrite}="set";
        return;
    }

######################
# schaltet zweig 1 und 2 , wenn $set befehl enthält , es wird nur MSwitch geschaltet, Devices werden dann 'mitgerissen'
    my $cs;
    $own_hash->{helper}{aktevent} = $eventcopy;
    if ( $triggerdevice eq "all_events" ) {
        $cs = "set $ownName $set $trigevent";
    }
    else {
        $cs = "set $ownName $set $trigevent";
    }

    if ( $attrrandomnumber ne '' ) {
        MSwitch_Createnumber($own_hash);
    }

    if ( $debugmode ne '2' ) {
        MSwitch_LOG( $ownName, 6, "-> Befehlsausführung ON/OFF mit Event $eventcopy:\n$cs" );
        my $errors = AnalyzeCommandChain( undef, $cs );
    }
    MSwitch_setdata( $own_hash, $ownName );
	$own_hash->{helper}{trigwrite}="set";
    return;
}

#########################

sub MSwitch_Eventmap(@) {
    my ( $hash, $name, $eventcopy ) = @_;
    return $eventcopy if !exists $data{MSwitch}{$name}{Eventmap};
    my $showevents = AttrVal( $name, "MSwitch_generate_Events", 0 );
	
	
	$showevents = MSwitch_checkselectedevent( $hash, "EVENT_ORG" );
    readingsSingleUpdate( $hash, 'EVENT_ORG', $eventcopy, $showevents );

    my @ecopy = split( /:/, $eventcopy, 3 );
    my $maphash = $data{MSwitch}{$name}{Eventmap};
    for my $key ( keys %$maphash ) {

        my $inhalt;
        my $change;
        my $part;
        my $muster;
        $inhalt = $data{MSwitch}{$name}{Eventmap}{$key};

        my @ihalt = split( /:/, $inhalt, 2 );
        $change = $ihalt[0];
        $part   = $ihalt[1];

        $key =~ s/\[#dp\]/\\:/g;
        $change =~ s/\[#dp\]/:/g;

        $muster = qr{$key};

        if ( !defined $part || $part eq "EVENT" ) {
            $ecopy[0] =~ s/$muster/$change/g;
            $ecopy[1] =~ s/$muster/$change/g;
            $ecopy[2] =~ s/$muster/$change/g;
        }

        if ( $part eq "EVTPART1" ) {
            $ecopy[0] =~ s/$muster/$change/g;
        }

        if ( $part eq "EVTPART2" ) {
            $ecopy[1] =~ s/$muster/$change/g;
        }

        if ( $part eq "EVTPART3" ) {
            $ecopy[2] =~ s/$muster/$change/g;
        }

        if ( !defined $part || $part eq "EVENTFULL" ) {
            $eventcopy =~ s/$muster/$change/g;
            return $eventcopy;
        }
        if ( !defined $ecopy[0] or $ecopy[0] eq "" ) { $ecopy[0] = "undef"; }
        if ( !defined $ecopy[1] or $ecopy[1] eq "" ) { $ecopy[1] = "undef"; }
        if ( !defined $ecopy[2] or $ecopy[2] eq "" ) { $ecopy[2] = "undef"; }
        $eventcopy = join ":", @ecopy;
    }
    return $eventcopy;
}

#########################

sub MSwitch_Readings(@) {

    my ( $hash, $name, $trigger ) = @_;
    return if !exists $data{MSwitch}{$name}{Readings};
    my $keyhash = $data{MSwitch}{$name}{Readings};
    for my $readingraw ( keys %$keyhash ) {
        my ( $reading, $totrigger ) = split( /:/, $readingraw, 2 );

        if ( !defined $totrigger || $totrigger eq "" ) {
            $totrigger = ".*";
        }

        if ( $trigger =~ m/$totrigger/ ) {
        }
        else {
            next;
        }
        my $cs = "{" . $data{MSwitch}{$name}{Readings}{$readingraw} . "}";
        $cs = MSwitch_dec( $hash, $cs );
        $cs = MSwitch_makefreecmd( $hash, $cs );
        my $result = eval($cs);

        $data{MSwitch}{$name}{setdata}{$reading} = $result;
    }
    return;
}

###############################
sub MSwitch_history(@) {
    my (
        $own_hash,   $ownName,   $showevents, $devName,
        $aktsectime, $evhistory, $eventcopy
    ) = @_;

    my $evde      = ( split( /:/, $eventcopy ) )[0];    #ACHTUNG
    my $evwert    = ( split( /:/, $eventcopy ) )[2];    #ACHTUNG
    my $evreading = ( split( /:/, $eventcopy ) )[1];    #ACHTUNG

    my @eventfunction;
    my @eventfunctiontime;

    if ( ReadingsVal( $ownName, ".Trigger_device", "no_trigger" ) eq
        'all_events' )
    {
        @eventfunction =
          split( / /, $own_hash->{helper}{eventhistory}{$evde}{$evreading} )
          if exists $own_hash->{helper}{eventhistory}{$evde}{$evreading};
        @eventfunctiontime =
          split( / /,
            $own_hash->{helper}{eventhistory}{timer}{$evde}{$evreading} )
          if exists $own_hash->{helper}{eventhistory}{timer}{$evde}{$evreading};
    }
    else {
        @eventfunction =
          split( / /, $own_hash->{helper}{eventhistory}{$evreading} )
          if exists $own_hash->{helper}{eventhistory}{$evreading};
        @eventfunctiontime =
          split( / /, $own_hash->{helper}{eventhistory}{timer}{$evreading} )
          if exists $own_hash->{helper}{eventhistory}{timer}{$evreading};
    }

    unshift( @eventfunction,     $evwert );
    unshift( @eventfunctiontime, $aktsectime );

    while ( @eventfunction > $evhistory ) {
        pop(@eventfunction);
    }

    while ( @eventfunctiontime > $evhistory ) {
        pop(@eventfunctiontime);
    }

    my $neweventfunction     = join( ' ', @eventfunction );
    my $neweventfunctiontime = join( ' ', @eventfunctiontime );

    if ( ReadingsVal( $ownName, ".Trigger_device", "no_trigger" ) eq
        'all_events' )
    {
        $own_hash->{helper}{eventhistory}{$evde}{$evreading} =
          $neweventfunction;
        $own_hash->{helper}{eventhistory}{timer}{$evde}{$evreading} =
          $neweventfunctiontime;
    }
    else {
        $own_hash->{helper}{eventhistory}{$evreading} = $neweventfunction;
        $own_hash->{helper}{eventhistory}{timer}{$evreading} =
          $neweventfunctiontime;
    }

    my $timestampreading =
      AttrVal( $ownName, 'MSwitch_Eventhistory_timestamp_to_Reading', "0" );
    my $realtimerreading =
      AttrVal( $ownName, 'MSwitch_Eventhistory_realtime_to_Reading', "0" );

    if ( AttrVal( $ownName, 'MSwitch_Eventhistory_to_Reading', "0" ) == 1 ) {
        my $count = 0;
        readingsBeginUpdate($own_hash);
        for my $testdevices (@eventfunction) {
            my $readname         = $evreading . "_h" . $count;
            my $readnametime     = $evreading . "_h" . $count . "_time";
            my $readnamerealtime = $evreading . "_h" . $count . "_realtime";

            my $realtime;
            $realtime = FmtDateTime( $eventfunctiontime[$count] )
              if $realtimerreading == 1;
            if ( ReadingsVal( $ownName, ".Trigger_device", "no_trigger" ) eq
                'all_events' )
            {
                readingsBulkUpdate( $own_hash, $devName . "_" . $readname, $testdevices,1 );
                readingsBulkUpdate( $own_hash,$devName . "_" . $readnametime,$eventfunctiontime[$count],1) if $timestampreading == 1;
                readingsBulkUpdate( $own_hash,$devName . "_" . $readnamerealtime, $realtime,1 ) if $realtimerreading == 1;

            }
            else {
                readingsBulkUpdate( $own_hash, $readname, $testdevices,1 );
                readingsBulkUpdate( $own_hash, $readnametime,$eventfunctiontime[$count],1 ) if $timestampreading == 1;
                readingsBulkUpdate( $own_hash, $readnamerealtime, $realtime,1 ) if $realtimerreading == 1;

            }

            $count++;
        }
        readingsEndUpdate( $own_hash, $showevents );
        return;
    }
}

###############################
sub MSwitch_checkbridge($$$) {
    my ( $hash, $name, $event ) = @_;
    my $bridgemode = ReadingsVal( $name, '.Distributor', '0' );
    my $expertmode = AttrVal( $name, 'MSwitch_Expert',          '0' );
    my $showevents = AttrVal( $name, 'MSwitch_generate_Events', '0' );
    my @bridge;
    my $zweig;
    my $eventpart;
    my $eventbedingung;
    my $foundcond;
    my $orgkey;
    my $etikeys  = $hash->{helper}{eventtoid};
    my $foundkey = "undef";

    return "no_bridge" if $expertmode eq "0";
    return "no_bridge" if $bridgemode eq "0";



MSwitch_LOG( $name, 6,"->> starte ccheckbridge: " );	

    for my $a ( sort keys %$etikeys ) 
	{
		
		
	
		
		
		
	MSwitch_LOG( $name, 6,"->> teste Eventhandler(Bridge): $a " );	
        @bridge         = ();
        $foundkey       = "undef";
        $orgkey         = $a;
        $foundcond      = "0";
        $eventbedingung = "";

		$a =~ s/\$SELF/$name/g;
		$a = MSwitch_check_setmagic_i( $hash, $a );





MSwitch_LOG( $name, 6,"->starte Test auf  Zusatzbedingung:" );
        if ( $a =~ m/(.*)\[(.*)\]/ ) {

            $foundcond      = "1";
            $eventpart      = $1;
            $eventbedingung = $2;
            MSwitch_LOG( $name, 6,"-> Zusatzbedingung gefunden: $a " );
            $a = $eventpart;
        }






        my $re = qr/$a/;
        $foundkey = $a if ( $event =~ /$re/ );
        next if $foundkey eq "undef";

		my $oldkey;
        if ( $foundkey ne "undef" ) { 
		$oldkey = $foundkey;
		$foundkey = $orgkey; 
		}
		
		MSwitch_LOG( $name, 6, "\n-> SUB BRIDGE foundkey " );
		MSwitch_LOG( $name, 6, "ORGKEY: $orgkey "  );
		MSwitch_LOG( $name, 6, "KEY: $oldkey "  );
		MSwitch_LOG( $name, 6, "VERGL 1: $re"  );
		MSwitch_LOG( $name, 6, "VERGL 2: $event"  );
		
		
		

		
        ##########################
        #	ausführen des gefundenen keys
        #
        @bridge = split( / /, $hash->{helper}{eventtoid}{$foundkey} )
          if exists $hash->{helper}{eventtoid}{$foundkey};

        #$zweig;
        next if @bridge < 1;
        $zweig = "on"  if $bridge[0] eq "cmd1";
        $zweig = "off" if $bridge[0] eq "cmd2";

        MSwitch_LOG( $name, 6,"\n->> ID Bridge gefunden: zweig: $bridge[0] , ID:$bridge[2] ");
		MSwitch_LOG( $name, 6, "      - BEDINGUNG: $re\n      - EVENT: $event");
		
		$showevents = MSwitch_checkselectedevent( $hash, "last_ID" );
		
		
		
		 MSwitch_LOG( $name, 6,"Showevents ID Update-> : ".$showevents);
       # readingsSingleUpdate( $hash, "last_ID", "ID_" . $bridge[2], $showevents );

#### bis hier ok

	readingsBeginUpdate($hash);
    readingsBulkUpdate( $hash, "last_ID", "ID_" . $bridge[2], $showevents );
    readingsEndUpdate( $hash, $showevents);
	
	
	
	
	MSwitch_LOG( $name, 6,"****** ok bis hier  +++++");
	
	############################
	#return;
	
        if ( $foundcond eq "1" ) 
		{
          
            my $eventparts = $hash->{helper}{evtparts}{parts};
            my @eventteile = split( /:/, $eventpart, $eventparts );
			
			MSwitch_LOG( $name, 6,"Eventteile-> : "."@eventteile");
			MSwitch_LOG( $name, 6,"Eventparts-> : "."$eventparts");
			
			
			
####################	
#return;
            my $position;
            for ( my $i = 0 ; $i < $eventparts ; $i++ ) 
			{
				
					MSwitch_LOG( $name, 6,"Eventteile i-> : ". $eventteile[$i] );
				
                if ( $eventteile[$i] =~ m/^.*$/ ) 
				{
                    $position = $i;
                }
            }


#return;


            my @eventsplit = split( /:/, $event );
            my $staris = $eventsplit[$position];
            my $newcondition = $eventbedingung;
########################
		
			
			
			
            if ( $staris =~ m/^-?\d+(?:[\.,]\d+)?$/ ) 
			{
                $newcondition =~ s/\*/$staris/g;
            }
            else 
			{
                $newcondition =~ s/\*/"$staris"/g;

                # teste auf string/zahl vergleich
                my $testccondition = $newcondition;
                $testccondition =~ s/ //g;
                if ( $testccondition =~ m/(".*"(>|<)\d+)/ ) 
				{
                    return 'undef';
                }
            }
  
            my $ret = MSwitch_checkcondition( $newcondition, $name, $event );
            next if $ret ne "true";
        }
	

###########################




	
		
#			}
#	return;
#	{
#		
#		my $re;
		
		
		
        MSwitch_Exec_Notif( $hash, $zweig, 'nocheck', $event, $bridge[2] );
    }

    if ( !defined $hash->{helper}{eventtoid}{$foundkey} ) {
        return "NO BRIDGE FOUND !";
    }
    return ( "bridge found", $zweig, $bridge[2] );
}

############################
sub MSwitch_fhemwebconf($$$$) {

    my ( $FW_wname, $d, $room, $pageHash ) =
      @_;    # pageHash is set for summaryFn.
    my $hash = $defs{$d};
    my $Name = $hash->{NAME};
    my @found_devices;
    $hash->{NOTIFYDEV} = 'no_trigger';
	my $showevents;
	$showevents = MSwitch_checkselectedevent( $hash, "EVENTCONF" );
    readingsSingleUpdate( $hash, "EVENTCONF", "start", $showevents );

    my $devstring;
    my $cmds;
    $cmds .=
"' reset_Switching_once loadHTTP timer:on,off del_repeats reset_device active del_function_data del_history_data:noArg inactive on off del_delays backup_MSwitch fakeevent exec_cmd_1 exec_cmd_2 wait del_repeats reload_timer change_renamed reset_status_counter:noArg reset_cmd_count ',";
    $devstring .= "'MSwitch_Self',";
    @found_devices = devspec2array("TYPE=.*");

    for (@found_devices) {
        my $test = getAllSets($_);
        if ( $test =~ m/.*'.*/ ) {
            MSwitch_LOG( $Name, 1,
"der Fhembefehl 'getAllSets' verursacht eine ungültige Rückgabe des Devices $_ , bitte den Modulautor informieren . Hierfür bitte den Devicetypen des Devices $_ angeben. "
            );
            $test =~ s/'//g;
        }
        $cmds      .= "'" . $test . "',";
        $devstring .= "'" . $_ . "',";
    }

    chop $devstring;
    chop $cmds;
    $cmds =~ s/\n//g;
    $cmds =~ s/\r//g;
    $devstring = "[" . $devstring . "]";
    $cmds      = "[" . $cmds . "]";
    my $fileend = "x" . rand(1000);
    my $trim_imports = MSwitch_Generator_TrimLegacyImports($hash);
    my ($at,$notify) = MSwitch_Generator_Legacy_Import_Sources(!$trim_imports,!$trim_imports,0);
    my $return = MSwitch_Generator_Legacy_Import_Menu($trim_imports);

    my $template = "";
    my $adress   = $templatefile . "01_inhalt.txt";
    my $def      = $adress;

    my $param = MSwitch_HttpParams($hash, $def);

    my ( $err, $templateinhalt ) = HttpUtils_BlockingGet($param);
    if (
        length($err) >
        1 )    # wenn ein Fehler bei der HTTP Abfrage aufgetreten ist
    {
        return;
    }

    my @templates = split( /\n/, $templateinhalt );

    for my $testdevices (@templates) {
        my ( $key, $val ) = split( /\|/, $testdevices );
        my $plainkey = ( split( /\./, $key ) )[0];
        $template .= "<option value=\"$plainkey\">$plainkey</option>";
    }

    my @files = <./FHEM/MSwitch/*.txt>;

    for my $testdevices (@files) {
        my @string = split( /\//, $testdevices );
        $string[3] =~ s/\.txt//g;
        $template .=
          "<option value=\"local/$string[3]\">local / $string[3]</option>";
    }

    $return .=
"<input name=\"template\" id=\"importTEMPLATE\" type=\"button\" value=\"import Template\" onclick=\"javascript: loadtemplate()\"\">";
    $return .=
        "<select id =\"templatefile\"  name=\"\"  >"
      . "<option value=\"empty_template\">empty_template</option>"
      . $template
      . "</select>";

    $return .= "
	</div>
	<br><br>
	<div id='speicherbank' style='display: none;'>
	<hr>Hilfselder ( werden unsichtbar )<br>
	Speicherbank1 bank 1-4: 
	<input id='bank1' type='text' value=''>
	<input id='bank2' type='text' value=''>
	<input id='bank3' type='text' value=''>
	<input id='bank4' type='text' value=''>
	</div>

	<div id='speicherbank1' style='display: none;'>
	Speicherbank2 bank 5-8: 
	<textarea id='bank5'></textarea>
	<textarea id='bank6'></textarea>
	<textarea id='bank7'></textarea>
	<textarea id='bank8'></textarea>
	</div>
	<div id='speicherbank2' style='display: none;'>
	Speicherbank2 bank 9-12: 
	<textarea id='bank9'></textarea>
	<textarea id='bank10'></textarea>
	<textarea id='bank11'></textarea>
	<textarea id='bank12'></textarea>
	<br>&nbsp;<hr>
	</div>
	<table border='0'>
	<tr>
	<td id='help'>Hilfetext</td>
	<td id='help1'></td>
	</tr>
	</table>";

    $return .=
"<input type=\"button\" id = \"showtemplate\" value=\"zeige Template\" onclick=\"javascript: toggletemplate()\" style=\"display:none\">";
    $return .= "<br>&nbsp;<br>";
    $return .= "<div id='empty' style=\"display:none\">";
    $return .= "Template: ";
    $return .=
"<input type=\"text\" id = \"templatename\" value=\"\"  style=\"background-color:transparent\">";
    $return .=
"&nbsp;<input type=\"button\" id = \"savetemplata\" value=\"Template lokal speichern\"  style=\"\" onclick=\"javascript: savetemplate()\">";
    $return .=
"&nbsp;<input type=\"button\" id = \"\" value=\"FreeCmd kodieren\"  style=\"\" onclick=\"javascript: showkode()\">";

    $return .=
"&nbsp;<input type=\"button\" id = \"\" value=\"Hilfe\"  style=\"\" onclick=\"javascript: alert(\'Verfügbar ab V5.31\')\">";

    $return .= "<br>&nbsp;<br>";
    $return .= "<div id='decode' style=\"display:none\">";
    $return .=
"<textarea id='decode1' style='width: 100%; height: 100px'>### insert code ###</textarea>";
    $return .=
"<br><input type=\"button\" id = \"\" value=\"kodieren\"  style=\"\" onclick=\"javascript: decode()\">";
    $return .=
"&nbsp;<input type=\"button\" id = \"\" value=\"dekodieren\"  style=\"\" onclick=\"javascript: encode()\">";
    $return .= "<br>&nbsp;</div>";
    $return .=
"<textarea id='emptyarea' style='width: 100%; height: 300px'>### insert template ###</textarea><br>
	 <input type=\"button\" id = \"execbutton\" value=\"Template ausführen\" onclick=\"javascript: execempty()\">
	 <br>&nbsp;<br>
	 </div>";
    $return .= "<div id='importWIZARD' style=\"display:none\">
	<table border = ''>
	<tr>
	<td id='monitor' style=\"text-align: center; vertical-align: middle;\">
	<br><select disabled=\"disabled\" style=\"width: 50em;\" size=\"15\" id =\"eventcontrol\" multiple=\"multiple\"></select>
	<br>&nbsp;<br>
	</td>
	</tr>
	<tr>
	<td style=\"text-align: center; vertical-align: middle;\">
	<br>&nbsp;<br>
	<input name=\"saveconf\" id=\"saveconf\" type=\"button\" disabled=\"disabled\" value=\"save new config\" onclick=\"javascript: saveconfig('rawconfig','wizard')\"\">
	</td>
	</tr>
	<tr>
	<td style=\"display:none; text-align: center; vertical-align: middle;\">	
	<textarea disabled id='rawconfig' style='width: 600px; height: 400px'></textarea>
	
	</td>
	</tr>
	</table>
	</div>";
    $return .= "
	<div id='importAT' style='display:none'></div>
	<div id='importNOTIFY' style='display:none'></div>
	<div id='importCONFIG' style='display:none'></div>
	<div id='importTemplate'>importTemplate</div>
	";

    my $ownattr = getAllAttr($Name);
    my @owna    = split( / /, $ownattr );
    my $j1      = "
	<script type=\"text/javascript\">
	";
    $j1 .= "// VARS
	const ownattr = [];
	const INQ = [];
	const templateinfo= [];
	";
    for my $akt (@owna) {

        next if !defined $akt;
        next if $akt eq "";
        my @test = split( /:/, $akt );

        if ( !defined $test[1] ) { next; }
        $j1 .= "ownattr['$test[0]']  = '$test[1]';\n";
    }

    my $vupdatedigit = substr( $vupdate, 1, length($vupdate) - 1 );
    $j1 .= "// firstconfig
	var logging ='off';
	var devices = " . $devstring . ";
	var cmds = " . $cmds . ";
	var i;
	var templatefile='" . $templatefile . "';
	var len = devices.length;
	var o = new Object();
	var devicename= '" . $Name . "';
	var mVersion= '" . $version . "';
	var MSDATAVERSION = '" . $vupdate . "';
	var MSDATAVERSIONDIGIT = " . $vupdatedigit . ";
	var notify = " . $notify . ";
	var at = " . $at . ";";

    if ( exists $hash->{helper}{template} ) {
        $j1 .= "var templatesel ='" . $hash->{helper}{template} . "';";
    }
    else {
        $j1 .= "var templatesel ='';";
    }

    $j1 .= "\$(document).ready(function() {
    \$(window).load(function() {
	name = '$Name';
    loadScript(\"pgm2/MSwitch_Wizard.js?v=" . $fileend
      . "\", function(){start1(name)});";

    if ( defined $hash->{helper}{template} ne "no"
        && $hash->{helper}{template} ne "no" )
    {
        $hash->{helper}{template} = 'no';
    }

    $j1 .= "return;
	}); 
	});
	</script>";

    $return .= $j1;
    return $return;
}
############################
############################

sub MSwitch_fhemwebFn($$$$) {

    my ( $FW_wname, $d, $room, $pageHash ) =
      @_;    # pageHash is set for summaryFn.
    my $hash          = $defs{$d};
    my $Name          = $hash->{NAME};
    my $language = MSwitch_UI_Language($Name);
    my $ui_text = MSwitch_UI_Texts($language);
    my $jsvarset      = '';
    my $j1            = '';
    my $border        = 0;
    my $ver           = ReadingsVal( $Name, '.V_Check', '' );
    my $expertmode    = AttrVal( $Name, 'MSwitch_Expert', '0' );
    my $debugmode     = AttrVal( $Name, 'MSwitch_Debug', 0 );
    my $selftrigger   = AttrVal( $Name, "MSwitch_Selftrigger_always", 0 );
    my $devicemode    = AttrVal( $Name, 'MSwitch_Mode', $startmode );
    my $triggerdevice = ReadingsVal( $Name, '.Trigger_device', 'no_trigger' );
    my $noshow        = 0;
    my @hidecmds  = split( /,/, AttrVal( $Name, 'MSwitch_Hidecmds', 'undef' ) );
    my $debughtml = "";
    my $testgroups = $data{MSwitch}{$Name}{groups};
    my @msgruppen  = keys %$testgroups;
    my $info       = '';
    my $system     = "";

    my $comsystem   = "";
    my $confdevice  = "";
    delete $hash->{MSwitch_Configdevice}; # Legacy status now rendered in the header.
    my $offlinemsg  = "";
    delete $hash->{MSwitch_Experimental_mode};
    delete $hash->{MSwitch_Undo_mode};

    my @found_devices = devspec2array("TYPE=MSwitch:FILTER=.msconfig=1");
    if (@found_devices > 0) {
        $rename  = ReadingsVal($found_devices[0], 'MSwitch_rename', 'off');
        $showcom = ReadingsVal($found_devices[0], 'MSwitch_Komment', 'off');
        $confdevice = $found_devices[0];
    } else {
        $rename = "off";
        $showcom = "off";
    }

    if ( exists $data{MSwitch}{runningbackup}
        && $data{MSwitch}{runningbackup} eq "ja" )
    {

        $offlinemsg =
"<table border='0' class='block wide' id='MSwitchWebTR' nm='$hash->{NAME}' cellpadding='4' style='border-spacing:0px;'>
						<tr>
						<td style='height: MS-cellhighstandart;width: 100%;' colspan='3'>
						<center>MSwitch-System ist Offline ( Restoremodus ). Fhemneustart erforderlich.
						</td>
						</tr>
					</table><br>";
    }

    MSwitch_defineWidgets($hash);

    if ( AttrVal( $Name, 'MSwitch_Comment_to_Room', '0' ) eq "1"
        || $showcom eq "on" )
    {
        my $current = AttrVal( $Name, "comment", "" );
        if ( $current ne "" ) {
            $comsystem =
              "<table border='0'  cellpadding='4' style='border-spacing:0px;'>
				<tr>
				<td>&nbsp;</td>
				<td style='height: MS-cellhighstandart;width: 100%;' >
				$current
				</td>
				<td>&nbsp;</td>
				</tr>
			</table>";
        }
    }

    if (   AttrVal( $Name, 'MSwitch_SysExtension', "0" ) =~ m/(0|1)/s
        && exists $data{MSwitch}{$Name}{Ansicht}
        && $data{MSwitch}{$Name}{Ansicht} eq "room" )
    {
        if ( $comsystem ne "" ) { return $comsystem }
        return;
    }

    my @affecteddevices =
      split( /,/, ReadingsVal( $Name, '.Device_Affected', 'no_device' ) );
    my $affectednames = ReadingsVal( $Name, '.Device_Affected', 'no_device' );
    $affectednames =~ s/-AbsCmd[1-9]{1,3}//g;
    $affectednames =~ s/MSwitch_Self/$Name/g;
    my @affectedklartext = split( /,/, $affectednames );

    if (   AttrVal( $Name, 'MSwitch_SysExtension', "0" ) =~ m/(1|2)/s
        && ReadingsVal( $Name, '.sysconf', '' ) ne "" )
    {
  
		$system = MSwitch_Asc(ReadingsVal( $Name, '.sysconf', '' ));
        ## platzhalter fuer benoetigte readings (informid)
		#$system="<div id=\"\$Nameweekdayreading\" style=\"display: none;\"></div><span id='\$Nameinnersystem'></span>".$system;
        $system =
            "<script type=\"text/javascript\">var nameself ='"
          . $Name
          . "';</script>"
          . $system;

        ###############################

        if ( $system =~ m/\[Reading:(.*?)\]/s ) {
            my $count = 0;
            while ( $system =~ m/\[Reading:(.*?)\]/s ) {
                $count++;
                last if $count > 100;
                my $argumente;
                my $orgwidget = $1;
                my @args = ( split /:/, $1 );
                if ( @args == 1 ) {
                    my $reading = $args[0];
                    my $current = ReadingsVal( $Name, $reading, 'undef' );
                    my $widget  = "";
                    $widget ="<span class=\"dval\" informid=\"$Name-$reading\">$current</span>";
                    $system =~ s/\[Reading:$orgwidget\]/$widget/g;
                }
            }
        }

################

	my $tmswitchsetlist = AttrVal( $Name, 'MSwitch_setList', "undef" );
	if ($tmswitchsetlist ne "undef"){
            my @testdynsetlist = split( / /, $tmswitchsetlist );

            for my $test (@testdynsetlist) {
					# Anwenden_auf:[TYPE=MSwitch]
					if ( $test =~ m/(.*):\[(.*)\](.*)/ ) {
                    my @tfound_devices = devspec2array($2);
					
					my $testreadingarg = join( ',', @tfound_devices );
                    my $tsetreading            = $1;
					$data{MSwitch}{mssetlist}{$tsetreading} = $testreadingarg;
                }
			}
		}
        

##############
        if ( $system =~ m/\[RAW:(.*?)\]/s ) {
            my $count = 0;
            while ( $system =~ m/\[RAW:(.*?)\]/s ) {
                $count++;
                last if $count > 100;
                my $argumente;
                my $orgwidget = $1;

                my @args = ( split /:/, $1 );
                if ( @args == 1 ) {
                    my $reading = $args[0];
                    my $current = ReadingsVal( $Name, $reading, 'undef' );
                    my $widget  = "$current";
                    $system =~ s/\[RAW:$orgwidget\]/$widget/g;
                }
            }
        }

        if ( $system =~ m/\[Widget:(.*?)\]/s ) {
            my $setlist = AttrVal( $Name, 'setList', "" );
            $setlist =~ s/\n/ /g;
            my @slist = split / /, $setlist;
            for (@slist) {
                my ( $sname, $sargs ) = split( /:/, $_, 2 );
                next if ( !defined $sname );
                $data{MSwitch}{$Name}{setlist}{$sname} = $sargs;
            }
            my $count = 0;
            while ( $system =~ m/\[Widget:(.*?)\]/s ) {
                $count++;
                last if $count > 100;
                my $argumente;
                my $orgwidget = $1;
                my @args      = ( split /:/, $1, 2 );
                my $reading   = $args[0];
                my $current   = ReadingsVal( $Name, $reading, 'undef' );
                if ( defined $args[1] ) {
                    $argumente = $args[1];
				}
                else {
                    $argumente = $data{MSwitch}{$Name}{setlist}{$reading};
                }
				
				if (exists $data{MSwitch}{mssetlist}{$reading}) 
				{
				$argumente=	$data{MSwitch}{mssetlist}{$reading};
				}
                my $widget =
                    "<div class='fhemWidget' cmd='"
                  . $reading
                  . "' reading='"
                  . $reading
                  . "' dev='"
                  . $Name
                  . "' arg='"
                  . $argumente
                  . "' current='"
                  . $current
                  . "'></div>";
                $system =~ s/\[Widget:$orgwidget\]/$widget/g;
            }
        }
	delete $data{MSwitch}{mssetlist};


        #################################

        if ( $system =~ m/\[MSwitch_Widget:(.*?)\]/s ) {
            for my $a ( keys %{ $data{MSwitch}{$Name}{activeWidgets} } ) {
                my $lastpart = "";
                while ( $system =~ m/\[MSwitch_Widget:$a(.*?)\]/s ) {
                    my $html    = $data{MSwitch}{Widget}{$a}{html};
                    my $reading = "";
                    if ( defined $1 ) {
                        $lastpart = $1;
                        my @args = split( /:/, $1, 2 );
                        if ( defined $args[1] ) {
                            my @string = split( /,/, $args[1] );
                            my @stringcompl = split( /,/, $args[1], 2 );
                            $html =~ s/READING/$string[0]/g;
                            my $current =
                              ReadingsVal( $Name, $string[0], 'undef' );
                            $html =~ s/CURRENT/$current/g;
                            $html =~ s/MIN/$string[1]/g  if defined $string[1];
                            $html =~ s/MAX/$string[3]/g  if defined $string[3];
                            $html =~ s/STEP/$string[2]/g if defined $string[2];
                            $html =~ s/ARGS/$stringcompl[1]/g
                              if defined $stringcompl[1];
                        }
                    }
                    $system =~
s/\[MSwitch_Widget:$a$lastpart\]/$data{MSwitch}{Widget}{$a}{script}$html/g;
                }
            }
        }

        $system =~ s/\$Name/$Name/g;
        $system =~ s/\$Callfrom/$data{MSwitch}{$Name}{Ansicht}/g;
        $system =~ s/#\[nl\]/\n/g;

        ## ersetze benoetigte readings fuer widgets
        my $x = 0;
        while ( $system =~ m/(.*)\[ReadingVal\:(.*)\:(.*)\](.*)/ ) {
            $x++;    # notausstieg notausstieg
            my $setmagic = ReadingsVal( $2, $3, 0 );
            $system =~ s/\[ReadingVal:$2:$3\]/$setmagic/g;
            last if $x > 20;    # notausstieg notausstieg
        }
    }

########## korrigiere version
###########################
##### konfigmode

    if (AttrVal($Name,'MSwitch_Modul_Mode','0') eq '0') {
        my $token = $FW_webArgs{mswImport} // '';
        if ($token ne '') {
            my $choice = MSwitch_Generator_Embedded_Route($hash,$token);
            return MSwitch_Generator_Embedded_Page($FW_wname,$d,$room,$pageHash,$choice,$language,$token)
                if $choice ne '';
            return '<div class="msw-import-expired">' . MSwitch_Modern_Escape(MSwitch_UI_WizardTexts($language)->{importExpired}) . '</div>';
        }
        my $selection = $hash->{helper}{generatorV9Import}
            ? '' : MSwitch_Generator_Legacy_Route($hash);
        if ($selection ne '') {
            return MSwitch_Generator_Legacy_Page($FW_wname,$d,$room,$pageHash,$selection,$language);
        }
    }
    if ( exists $hash->{helper}{mode} && $hash->{helper}{mode} eq "absorb"
        && !$hash->{helper}{generatorV9Import} ) {
        $rename = "off";
        my $ret = MSwitch_fhemwebconf( $FW_wname, $d, $room, $pageHash );
        return $ret;
    }

####################  TEXTSPRACHE
    my $LOOPTEXT;
    my $ATERROR;
    my $PROTOKOLL2;
    my $PROTOKOLL3;
    my $CLEARLOG;
    my $WRONGSPEC1;
    my $WRONGSPEC2;
    my $HELPNEEDED;
    my $WRONGCONFIG;
    my $VERSIONCONFLICT;
    my $INACTIVE;
    my $NOCONDITION;
    my $MSDISTRIBUTORTEXT;
    my $MSDISTRIBUTOREVENT;
    my $NOSPACE;
    my $MSTEST1 = "";
    my $MSTEST2 = "";
    my $EXECCMD;
    my $DUMMYMODE;
    my $RELOADBUTTON;
    my $RENAMEBUTTON;
    my $EDITEVENT;
    my $CLEARWINDOW;
    my $STOPLOG;

    $DUMMYMODE = $ui_text->{DUMMYMODE};
    $MSDISTRIBUTORTEXT = $ui_text->{MSDISTRIBUTORTEXT};
    $MSDISTRIBUTOREVENT = $ui_text->{MSDISTRIBUTOREVENT};
    $LOOPTEXT = $ui_text->{LOOPTEXT};
    $ATERROR = $ui_text->{ATERROR};
    $PROTOKOLL2 = $ui_text->{PROTOKOLL2};
    $PROTOKOLL3 = $ui_text->{PROTOKOLL3};
    $CLEARLOG = $ui_text->{CLEARLOG};
    $CLEARWINDOW = $ui_text->{CLEARWINDOW};
    $STOPLOG = $ui_text->{STOPLOG};
    $WRONGSPEC1 = $ui_text->{WRONGSPEC1};
    $WRONGSPEC2 = $ui_text->{WRONGSPEC2};
    $HELPNEEDED = $ui_text->{HELPNEEDED};
    $WRONGCONFIG = $ui_text->{WRONGCONFIG};
    $VERSIONCONFLICT = $ui_text->{VERSIONCONFLICT};
    $INACTIVE = $ui_text->{INACTIVE};
    $NOCONDITION = $ui_text->{NOCONDITION};
    $NOSPACE = $ui_text->{NOSPACE};
    $EXECCMD = $ui_text->{EXECCMD};
    $RELOADBUTTON = $ui_text->{RELOADBUTTON};
    $RENAMEBUTTON = $ui_text->{RENAMEBUTTON};
    $EDITEVENT = $ui_text->{EDITEVENT};
    $VERSIONCONFLICT =~ s/%EXPECTED%/$vupdate/g;
    $VERSIONCONFLICT =~ s/%ACTUAL%/$ver/g;


####################
    # loesche saveddevicecmd #
    if ( ReadingsVal( $Name, '.First_init', 'undef' ) ne 'done' ) {
        MSwitch_LoadHelper($hash);
    }

    my $cmdfrombase = "0";
    MSwitch_del_savedcmds($hash);

    if ( AttrVal( $Name, 'MSwitch_Debug', "0" ) eq '4' ) {
        $border = 1;
    }

    #versetzen nach ATTR
    if ( AttrVal( $Name, 'MSwitch_RandomNumber', '' ) eq '' ) {
        delete $hash->{READINGS}{RandomNr};
        delete $hash->{READINGS}{RandomNr1};
    }
####################
### teste auf new defined device
    my $hidden = '';
    if ( AttrVal( $Name, 'MSwitch_Debug', "0" ) eq '4' ) {
        $hidden = '';
    }
    else {
        $hidden = 'hidden';
    }

    #$hidden = '';

    my $triggerdevices = '';
    my $events         = ReadingsVal( $Name, '.Device_Events', '' );
    my @eventsall      = split( /#\[tr\]/, $events );
    my $Triggerdevice  = ReadingsVal( $Name, '.Trigger_device', '' );
    my $triggeron      = ReadingsVal( $Name, '.Trigger_on', '' );
    if ( !defined $triggeron ) { $triggeron = "" }
    my $triggeroff = ReadingsVal( $Name, '.Trigger_off', '' );
    if ( !defined $triggeroff ) { $triggeroff = "" }
    my $triggercmdon = ReadingsVal( $Name, '.Trigger_cmd_on', '' );
    if ( !defined $triggercmdon ) { $triggercmdon = "" }
    my $triggercmdoff = ReadingsVal( $Name, '.Trigger_cmd_off', '' );
    if ( !defined $triggercmdoff ) { $triggercmdoff = "" }
    my $disable = "";

    my %korrekt;
    for (@eventsall) {
        $korrekt{$_} = 'ok';
    }
    $korrekt{$triggeron}     = 'ok';
    $korrekt{$triggeroff}    = 'ok';
    $korrekt{$triggercmdon}  = 'ok';
    $korrekt{$triggercmdoff} = 'ok';

    my @eventsallnew;
    for my $name ( sort keys %korrekt ) {
        push( @eventsallnew, $name ) if ( $name ne "match_sequenz" );
    }

    if ( AttrVal( $Name, 'MSwitch_Sequenz', '0' ) ne "0" )

    {
        push @eventsallnew, 'match_sequenz';

    }

    @eventsall = @eventsallnew;

    if ( AttrVal( $Name, 'MSwitch_Mode', 'Notify' ) eq "Notify" ) {
        $triggeroff = "";
        $triggeron  = "";
    }

    if ( AttrVal( $Name, 'MSwitch_Mode', 'Notify' ) eq "Dummy" ) {

        $triggeroff = "";
        $triggeron  = "";
    }

    if ( AttrVal( $Name, 'MSwitch_Mode', 'Notify' ) eq "Toggle" ) {
        $triggeroff    = "";
        $triggercmdoff = "";
        $triggercmdon  = "";
    }

    #eigene trigger festlegen
    my $optionon       = '';
    my $optiongeneral  = '';
    my $optioncmdon    = '';
    my $alltriggers    = '';
    my $scripttriggers = '';
    my $to             = '';
    my $toc            = '';

  LOOP12: for (@eventsall) {
        $alltriggers .= "<option value=\"$_\">" . $_ . "</option>";
        $scripttriggers .= "\"$_\": 1 ,";

        if ( $_ eq 'no_trigger' ) { next LOOP12; }

        if ( $triggeron eq $_ ) {
            $optionon =
                $optionon
              . "<option selected=\"selected\" value=\'$_\'>"
              . $_
              . "</option>";
            $to = '1';
        }
        else {
            $optionon .= "<option value=\'$_\'>" . $_ . "</option>";
        }

        if ( $triggercmdon eq $_ ) {
            $optioncmdon =
                $optioncmdon
              . "<option selected=\"selected\" value=\'$_\'>"
              . $_
              . "</option>";
            $toc = '1';
        }
        else {
            $optioncmdon .= "<option value=\'$_\'>" . $_ . "</option>";
        }

    }

    # selectfield aller verfuegbaren events erstellen

    my @alloptions = @eventsall;

    push @alloptions, $triggeron, $triggeroff, $triggercmdoff, $triggercmdon;

    my %seen;
    @alloptions = grep { !$seen{$_}++ } @alloptions;

    for my $op (@alloptions) {
        $op =~ s/\s+$//;
        $optiongeneral .= "<option value=\'$op\'>" . $op . "</option>";
    }

    chop($scripttriggers);

    if ( $to eq '1' ) {
        $optionon =
          "<option value=\"no_trigger\">no_trigger</option>" . $optionon;
    }
    else {
        $optionon =
"<option selected=\"selected\" value=\"no_trigger\">no_trigger</option>"
          . $optionon;
    }

    if ( $toc eq '1' ) {
        $optioncmdon =
          "<option value=\"no_trigger\">no_trigger</option>" . $optioncmdon;
    }
    else {
        $optioncmdon =
"<option selected=\"selected\" value=\"no_trigger\">no_trigger</option>"
          . $optioncmdon;
    }

#############################################

    my $optioncmdoff = '';
    my $optionoff    = '';
    $to  = '';
    $toc = '';
    my $seqmatchoff    = '';
    my $seqmatchcmdoff = '';

  LOOP14: for (@eventsall) {
        if ( $_ eq 'no_trigger' ) { next LOOP14 }

        if ( $triggeroff eq $_ ) {
            $optionoff = $optionoff
              . "<option selected=\"selected\" value=\'$_\'>$_</option>";
            $to = '1';
        }
        else {
            $optionoff .= "<option value=\'$_\'>$_</option>";
        }

        if ( $triggercmdoff eq $_ ) {
            $optioncmdoff = $optioncmdoff
              . "<option selected=\"selected\" value=\'$_\'>$_</option>";
            $toc = '1';
        }
        else {
            $optioncmdoff .= "<option value=\'$_\'>$_</option>";
        }
    }

    if ( $to eq '1' ) {
        $optionoff =
          "<option value=\"no_trigger\">no_trigger</option>" . $optionoff;
    }
    else {
        $optionoff =
"<option selected=\"selected\" value=\"no_trigger\">no_trigger</option>"
          . $optionoff;
    }

    if ( $toc eq '1' ) {
        $optioncmdoff =
          "<option value=\"no_trigger\">no_trigger</option>" . $optioncmdoff;
    }
    else {
        $optioncmdoff =
"<option selected=\"selected\" value=\"no_trigger\">no_trigger</option>"
          . $optioncmdoff;
    }

    $optionon =~ s/\[bs\]/|/g;
    $optionoff =~ s/\[bs\]/|/g;
    $optioncmdon =~ s/\[bs\]/|/g;
    $optioncmdoff =~ s/\[bs\]/|/g;
    $optiongeneral =~ s/\[bs\]/|/g;

####################

    # moegliche affected devices und moegliche triggerdevices
    my $devicesets;
    my $deviceoption = "";
    my $selected     = "";
    my $errors       = "";
    my $javaform     = "";    # erhaelt javacode fuer uebergabe devicedetail
    my $cs           = "";
    my %cmdsatz;              # ablage desbefehlssatzes jedes devices
    my $globalon  = 'off';
    my $globalon1 = 'off';
    my @devicestotrigger;
    my @devicestotriggerzusatz;
    my $devicetotriggerselect = "no_trigger";

    push( @devicestotrigger,       "no_trigger" );
    push( @devicestotriggerzusatz, "no_trigger" );

    if ( ReadingsVal( $Name, '.Trigger_device', 'no_trigger' ) eq 'no_device' )
    {
        $devicetotriggerselect = "no_trigger";
    }

    if ( ReadingsVal( $Name, '.Trigger_device', 'no_trigger' ) eq 'no_trigger' )
    {
        $devicetotriggerselect = "no_trigger";
    }

    if ( $expertmode eq '1' ) {
        push( @devicestotrigger,       "all_events" );
        push( @devicestotriggerzusatz, "GLOBAL" );
        if ( ReadingsVal( $Name, '.Trigger_device', 'no_trigger' ) eq
            'all_events' )
        {
            $globalon              = 'on';
            $devicetotriggerselect = "all_events";
        }
    }

    if ( AttrVal( $Name, 'MSwitch_Read_Log', "0" ) eq '1' ) {
        push( @devicestotrigger,       "Logfile" );
        push( @devicestotriggerzusatz, "LOGFILE" );
        if (
            ReadingsVal( $Name, '.Trigger_device', 'no_trigger' ) eq 'Logfile' )
        {
            $devicetotriggerselect = "Logfile";
        }
    }

    push( @devicestotrigger,       "MSwitch_Self" );
    push( @devicestotriggerzusatz, "MSwitch_Self ($Name)" );
    if ( ReadingsVal( $Name, '.Trigger_device', 'no_trigger' ) eq
        'MSwitch_Self' )
    {
        $devicetotriggerselect = "MSwitch_Self";
    }

    if ( !defined $devicetotriggerselect ) {

        MSwitch_LOG( $Name, 5,
            "$Name:undefined devicetotriggerselect - setze no_trigger" );
        $devicetotriggerselect = "no_trigger";
    }

################# achtung doppelsplit

    my $affecteddevices = ReadingsVal( $Name, '.Device_Affected', 'no_device' );

    # affected devices to hash
    my %usedevices;
    my @deftoarray = split( /,/, $affecteddevices );

    my $anzahl     = @deftoarray;
    my $anzahl1    = @deftoarray;
    my $anzahl3    = @deftoarray;

    my @testidsdev1 = MSwitch_Load_Details($hash);
	my @testidsdev= @testidsdev1;

    #PRIORITY
    # teste auf groessere PRIORITY als anzahl devices
    for (@testidsdev) {
        last if $_ eq "no_device";
        my @testid = split( /#\[NF\]/, $_ );
        my $x      = 0;
        my $id     = $testid[13];

        if ( defined $id ) {
            $anzahl = $id if $id > $anzahl;
        }
    }

    my $reihenfolgehtml = "";
    if ( $expertmode eq '1' ) {
        $reihenfolgehtml = "<select name = 'reihe' id=''>";
        for ( my $i = 1 ; $i < $anzahl + 1 ; $i++ ) {
            $reihenfolgehtml .= "<option value='$i'>$i</option>";
        }
        $reihenfolgehtml .= "</select>";
    }

### display
    my $hidehtml = "";
    $hidehtml = "<select name = 'hidecmd' id=''>";
    $hidehtml .= "<option value='0'>0</option>";
    $hidehtml .= "<option value='1'>1</option>";
    $hidehtml .= "</select>";
#########################################
    # SHOW
    # teste auf groessere PRIORITY als anzahl devices
    for (@testidsdev) {

        my @testid = split( /#\[NF\]/, $_ );
        my $x = 0;

        my $id = $testid[18];
        if ( defined $id ) {
            $anzahl1 = $id if $id > $anzahl;
        }
    }

#################################
    my $showfolgehtml = "";
    $showfolgehtml = "<select name = 'showreihe' id=''>";
    for ( my $i = 1 ; $i < $anzahl1 + 1 ; $i++ ) {
        $showfolgehtml .= "<option value='$i'>$i</option>";
    }
    $showfolgehtml .= "</select>";
######################################
    #ID
    my $idfolgehtml = "";
    if ( $expertmode eq '1' ) {
        # ID-Auswahl im gleichen Farbcode wie der Titel und der Event-Verteiler.
        my $idwechsel = q{var farbe = this.options[this.selectedIndex] ? this.options[this.selectedIndex].getAttribute('data-mswitch-id-color') : 'inherit'; this.style.setProperty('color',farbe,'important'); this.style.setProperty('border-left-color',farbe,'important'); $(this).closest('tr').find('.mswitch-id-title').css('color',farbe)};
        $idfolgehtml = "<select name = 'idreihe' id='' style='color:MS-IDSELECT-COLOR !important; border-left:4px solid MS-IDSELECT-COLOR !important; font-weight:bold;' onchange=\"$idwechsel\">";
        for ( my $i = -1 ; $i < $anzahl3 + 1 ; $i++ ) {
            next if $i < 0;
            my $farbe = MSwitch_ID_Farbe($i);
            my $anzeige = $i == 0 ? '-' : $i;
            $idfolgehtml .= "<option value='$i' data-mswitch-id-color='$farbe'>$anzeige</option>";
        }
        $idfolgehtml .= "</select>";
    }

    for (@deftoarray) {
        my ( $a, $b ) = split( /-/, $_ );
        $usedevices{$a} = 'on';
    }

    my $notype = AttrVal( $Name, 'MSwitch_Ignore_Types', "" );

    if (   AttrVal( $Name, 'MSwitch_Mode', 'Notify' ) eq "Dummy"
        && AttrVal( $Name, "MSwitch_Selftrigger_always", 0 ) == 0 )
    {
        $notype = ".*";
    }

    my $setpattern  = "";
    my $setpattern1 = "";

    ###### ersetzung ATTR oder READING
    if ( $notype =~ /(.*)\[(ATTR|READING):(.*):(.*)\](.*)/ ) {
        my $devname   = $3;
        my $firstpart = $1;
        my $lastpart  = $5;
        my $readname  = $4;
        my $type      = $2;
        $devname =~ s/\$SELF/$Name/;
        my $magic = ".*";
        $magic = AttrVal( $devname, $readname, ".*" ) if $type eq "ATTR";
        $magic = ReadingsVal( $devname, $readname, '.*' ) if $type eq "READING";
        $notype = $firstpart . $magic . $lastpart;
    }

    if ( $notype =~ /(")(.*)(")/ ) {
        my $reg = $2;
        if ( $reg =~ /(.*?)(s)(!=|=)([a-zA-Z]{1,10})(:?)(.*)/ ) {
            $reg         = $1 . $5 . $6;
            $setpattern1 = $4;
            $setpattern  = "=~" if ( $3 eq "=" );
            $setpattern  = "!=" if ( $3 eq "!=" );
            chop $reg if $6 eq "";
            $reg =~ s/::/:/g;
        }
        @found_devices = devspec2array("$reg");
    }
    else {
        $notype =~ s/ /|/g;
        @found_devices = devspec2array("TYPE!=$notype");
    }

    if ( $setpattern eq "=~" ) {
        my @found_devices_new;
        my $re = qr/$setpattern1/;
        for my $name (@found_devices) {
            my $cs = "set $name ?";
            my $errors = AnalyzeCommandChain( undef, $cs );
            if ( $errors =~ /$re/ ) {
                push @found_devices_new, $name;
            }
        }
        @found_devices = @found_devices_new;
    }

    if ( $setpattern eq "!=" ) {
        my @found_devices_new;
        my $re = qr/$setpattern1/;
        for my $name (@found_devices) {
            my $cs = "set $name ?";
            my $errors = AnalyzeCommandChain( undef, $cs );
            if ( $errors !~ /$re/ ) {
                push @found_devices_new, $name;
            }
        }
        @found_devices = @found_devices_new;
    }

    if ( !grep { $_ eq $Name } @found_devices ) {

        push @found_devices, $Name;
    }

    my $includewebcmd = AttrVal( $Name, 'MSwitch_Include_Webcmds', "0" );
	
	
    my $extensions    = AttrVal( $Name, 'MSwitch_Extensions',      "0" );
    my $MSwitchIncludeMSwitchcmds =
      AttrVal( $Name, 'MSwitch_Include_MSwitchcmds', "1" );
    my $MSwitchIncludeDevicecmds =
      AttrVal( $Name, 'MSwitch_Include_Devicecmds', "1" );
    my $Triggerdevicetmp = ReadingsVal( $Name, '.Trigger_device', '' );
    my $savecmds =
      AttrVal( $Name, 'MSwitch_DeleteCMDs', $deletesavedcmdsstandart );

    my @alldevices;
    my @alldevicesalias;
    my @selecteddevices;
    my @alldevicestype;
    my @alldevicesselected;

    my @nondevices;
    my $alert1 = "";

    if (   $triggerdevice ne "no_device"
        && $triggerdevice ne ""
        && $triggerdevice ne "MSwitch_Self"
        && $triggerdevice ne "all_events"
        && $triggerdevice ne "no_trigger" )
    {

        my $found1 = grep( /^$triggerdevice$/, @found_devices );
        my $found2 = grep( /^$triggerdevice$/, @msgruppen );
        if ( $found1 == 0 && $found2 == 0 ) {
            push( @nondevices,    $triggerdevice );
            push( @found_devices, $triggerdevice );

            $alert1 =
'<span style="display:inline-block; padding: 4px; border:1px solid black; background: red;">Dieses Device ist nicht vorhanden, Namenskorrektur noetig: ';
            $alert1 .=
                "<input style='display:none;' disabled name='' id ='ren1_"
              . $triggerdevice
              . "' type='text' value='$triggerdevice'>";
            $alert1 .= "";
            $alert1 .=
                "<input name='' id ='ren2_"
              . $triggerdevice
              . "' type='text' value=''>";
            $alert1 .=
"&nbsp;<input name='' type='button' value='umbenennen' onclick=\"rename('"
              . $triggerdevice . "')\">";
            $alert1 .= "</span>";
        }
    }

    for my $testname (@affectedklartext) {
        next if $testname eq "FreeCmd";
        my $found = grep( /^$testname$/, @found_devices );
        if ( $found == 0 ) {
            push( @nondevices,    $testname );
            push( @found_devices, $testname );
        }
    }


  LOOP9: for my $name ( sort @found_devices ) {
        next if ( $name eq "no_device" );
        my @gefischt = grep( /$name/, @affectedklartext );

        my $selectedtrigger = '';
        my $devicealias = AttrVal( $name, 'alias', "" );
        my $devicewebcmd = AttrVal( $name, 'webCmd', "noArg" );    # webcmd des devices
        my $devicehash = $defs{$name};            #devicehash
		my $deviceTYPE = "";
        $deviceTYPE = $devicehash->{TYPE} if exists $devicehash->{TYPE};

        # triggerfile erzeugen
        if ( $Triggerdevicetmp eq $name ) {
            $selectedtrigger = 'selected=\"selected\"';
            if ( $name eq 'all_events' ) { $globalon = 'on' }
            $devicetotriggerselect = "$name";
        }
        push( @devicestotrigger, "$name" );
        my $inhalt = "$name (a:$devicealias t:$deviceTYPE)";

        $inhalt =~ s/\'//g;
        push( @devicestotriggerzusatz, $inhalt );

        # filter auf argumente on oder off ;
        if ( $name eq '' ) { next LOOP9; }

        # abfrage und auswertung befehlssatz
        if (    $MSwitchIncludeDevicecmds eq '1' and $hash->{MSwitch_Init} ne "define" and @gefischt > 0 )
        {
            if ( exists $data{MSwitch}{devicecmds1}{$name}&& $savecmds ne "nosave" )
            {
                $cmdfrombase = "1";
                $errors      = $data{MSwitch}{devicecmds1}{$name};
            }
            else 
			{
                $errors = getAllSets($name);
                if ( $savecmds ne "nosave" ) 
				{
                    $data{MSwitch}{devicecmds1}{$name} = $errors;
                    $data{MSwitch}{last_devicecmd_save} = time;
                }
            }
        }
        else 
		{
            $errors = '';
        }

        if ( !defined $errors ) {
            $errors = '';
        }

        $errors = '|' . $errors;
        $errors =~ s/\| //g;
        $errors =~ s/\|//g;

        if (    $includewebcmd eq '1'
            and $devicewebcmd ne "noArg"
            and $hash->{MSwitch_Init} ne "define" )
        {
            my $device = '';
            my @webcmd = split( /:/, $devicewebcmd );
            for (@webcmd) {
                $_ =~ tr/ /:/;
                my @parts = split( /:/, $_ );
                if ( !defined $parts[1] || $parts[1] eq '' ) {
                    $device .= $parts[0] . ':noArg ';
                }
                else {
                    $device .= $parts[0] . ':' . $parts[1] . ' ';
                }
            }
            chop $device;
            $devicewebcmd = $device;
            $errors .= ' ' . $devicewebcmd;
        }

        if ( $MSwitchIncludeMSwitchcmds eq '1' and $hash->{MSwitch_Init} ne "define" ) {
            my $usercmds = AttrVal( $name, 'MSwitchcmd', '' );
            if ( $usercmds ne '' ) {
                $usercmds =~ tr/:/ /;
                $errors .= ' ' . $usercmds;
            }
        }

        if ( $extensions eq '1' ) {
            $errors .= ' ' . 'MSwitchtoggle:textfieldLong';
        }

        $errors .= ' ' . '[FREECMD]:textfieldLong';

        if ( $errors ne '' ) {
            if ( exists $usedevices{$name} && $usedevices{$name} eq 'on' ) {
                push( @alldevicesselected, $name );
            }

            # befehlssatz fuer device in scalar speichern
            $cmdsatz{$name} = $errors;
            $devicealias =~ s/\'//g;
            push( @alldevicesalias, $devicealias );
            push( @alldevices,      $name );
            push( @alldevicestype,  InternalVal( $name, 'TYPE', '' ) );

        }
        else {
            #nothing
        }
    }

    # FREECMD zufuegen
    my $select = index( $affecteddevices, 'FreeCmd', 0 );
    if ( $select > -1 ) {
        push( @alldevicesselected, 'FreeCmd' );
    }

    # MSWITCH SELF zufuegen

    $select = index( $affecteddevices, 'MSwitch_Self', 0 );
    if ( $select > -1 ) {
        push( @alldevicesselected, 'MSwitch_Self' );
    }

    # GRUPPENSUCHEN
    my @areadings = keys %{ $data{MSwitch}{$Name}{groups} };
    for my $key (@areadings) {

        my $fullname = $key;
        my $re       = qr/$fullname/;
        my @test     = grep ( /$re/, @deftoarray );
        if ( @test > 0 ) {

            if ( grep( /$key/, @alldevicesselected ) == 0 ) {

                push( @alldevicesselected, $key );
            }

        }
        push( @alldevicesalias, "" );
        push( @alldevices,      $key );
        push( @alldevicestype,  InternalVal( $key, 'TYPE', '' ) );
    }

####

    unshift @alldevices, "MSwitch_Self";
    unshift( @alldevicesalias, "" );
    unshift( @alldevicestype,  "MSwitch" );
    unshift @alldevices, "FreeCmd";
    unshift( @alldevicestype, "MSwitch" );

####################
    # #devices details
    # steuerdatei
    my $controlhtml;
    $controlhtml = "
<!-- folgende HTML-Kommentare duerfen nicht geloescht werden -->
<!-- 
info: festlegung einer zellenhoehe
MS-cellhigh=30;
-->
<!--
MS-cellhighstandart
MS-cellhighexpert
MS-cellhighdebug
MS-IDSATZ
MS-NAMESATZMS-ACTIONSATZ
MS-SET1
MS-SET2
MS-COND1
MS-COND2
MS-EXEC1
MS-EXEC2
MS-DELAYset1
MS-DELAYset2
MS-REPEATset
MS-COMMENTset
MS-HELPpriority
MS-HELPonoff
MS-HELPcondition
MS-HELPexit
MS-HELPtimer
MS-HELPrepeats
MS-HELPexeccmd
MS-HELPdelay
MS-DEVICEID
--> 
<!--MS-AKTDEVICE-EDIT  name='MS-AKTDEVICE-EDIT' id='MS-AKTDEVICE-EDIT'  -->
<!-- start htmlcode -->
<!--start devices -->
	<table border='0' class='block wide' name='' id='' nm='test1' cellpadding='0' style='border-spacing:0px;'>
	<tr>
	<td width='100%' nowrap><strong>
MS-NAMESATZ
</td>
	<td align='right' nowrap>
	<!--
		<input type='button' value='test' onclick='javascript: testfeld(\"MS-AKTDEVICE\") '>
	--> 
	<input id='MS-AKTDEVICE-BUTTON' text1='close action' text2='edit action' name='MS-AKTDEVICE-BUTTON' type='button' value='edit action' onclick='javascript: showedit(\"MS-AKTDEVICE\") '>
	<input id='' name='' type='button' value='Info' onclick='javascript: Fullinf(\"MS-AKTDEVICE\") '>

	MS-ACTIONSATZ&nbsp;&nbsp;&nbsp;
	</td>
	
	<td align='right' nowrap>
	MS-IDSATZ&nbsp;MS-HELPpriority
	</td>
	</tr>
	
	<tr name='MS-AKTDEVICE-PLAIN'>
	<td colspan='3' nowrap>&nbsp;</td>
	</tr>
	
	<tr name='MS-AKTDEVICE-PLAIN'>
	<td width='100%' colspan='2' nowrap >MS-SET1PLAIN</td>
	
	<td align='right'>
	</td>
    </tr>

	<tr>
	<td colspan='3'>MS-COMMENTset</td>
	</tr>

<!-- XXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXx -->

<tr style='display: none;'>
	<td colspan='3'><input type='text' size ='100'  id='MS-AKTDEVICE-SAVE' value='empty'></td>
	</tr>

<tr style='display: none;' id='MS-AKTDEVICE-SAVE-BUTTON'  >
	<td colspan='3'>&nbsp;<br><input onclick='setTimeout(function() {
            formsubmit();}, 100);' style=' BACKGROUND-COLOR: red;' type='Button' value='action unsaved - save all actions'></td>
	</tr>
	
<!-- xxx -->	
<tr name='MS-AKTDEVICE-EDIT' style='display:none;'>	<td colspan='3'><hr>
	</td>
	</tr>
	
<tr name='MS-AKTDEVICE-EDIT' style='display:none;'>	<td colspan='3'>

	<table border='0'>
	
	<tr>
	<td rowspan='6'>CMD&nbsp;1&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;</td>
	</tr>
		
	<tr>
	<td>MS-HELPonoff</td>
	<td style='height: MS-cellhighstandart;width: 100%;'>MS-SET1</td>
	</tr>
	
	<tr>
	<td>MS-HELPcondition</td>
	<td style='height: MS-cellhighstandart;width: 100%'>MS-COND1</td>
	</tr>
	
	<tr>
	<td></td>
	<td style='height: MS-cellhighdebug;width: 100%'>MS-TEST-1MS-CONDCHECK1</td>
	</tr>
	
	<tr>
	<td>MS-HELPexeccmd</td>
	<td style='height: MS-cellhighexpert;width: 100%'>MS-EXEC1</td>
	</tr>
	
	<tr>
	<td>MS-HELPdelay</td>
	<td style='height: MS-cellhighexpert;width: 100%'>MS-DELAYset1</td>
	</tr>
		
	</table>
		</td>
	</tr>
	
<!-- xxx -->	
		
<tr name='MS-AKTDEVICE-EDIT' style='display:none;'>	<td colspan='3'><hr>
	</td>
	</tr>

<tr name='MS-AKTDEVICE-EDIT' style='display:none;'>	<td colspan='3'>
	<table border='0'>
	<tr>
		<td rowspan='6'>CMD&nbsp;2&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;</td>
	</tr>
		
		<tr>
		<td>MS-HELPonoff</td>
		<td style='height: MS-cellhighstandart;width: 100%;'>MS-SET2</td>
	</tr>
	<tr>
		<td>MS-HELPcondition</td>
		<td style='height: MS-cellhighstandart;width: 100%'>MS-COND2</td>
	</tr>
	<tr>
		<td></td>
		<td style='height: MS-cellhighdebug;width: 100%'>MS-TEST-2MS-CONDCHECK2</td>
	</tr>
	<tr>
		<td>MS-HELPexeccmd</td>
		<td style='height: MS-cellhighexpert;width: 100%'>MS-EXEC2</td>
	</tr>
	
		<tr>
		<td>MS-HELPdelay</td>
		<td style='height: MS-cellhighexpert;width: 100%'>MS-DELAYset2</td>
	</tr>
		
		</table>
		
		</td>
	</tr>
<!-- xxx -->	

<tr name='MS-AKTDEVICE-EDIT' style='display:none;'>	<td colspan='3'><hr>
	</td>
	</tr>
	<tr name='MS-AKTDEVICE-EDIT' style='display:none;'>
		<td style='height: MS-cellhighexpert;'colspan='3' nowrap>MS-HELPrepeats&nbsp;MS-REPEATset</td>
	</tr>
	
</table>
<br>
<!-- end devices-->

";

    # Wie bisher hat eine eigene Develop_Affected-Vorlage Vorrang.
    if ( AttrVal( $Name, 'MSwitch_Modul_Mode', '0' ) ne '1' ) {
        $controlhtml = MSwitch_Modern_Branch_Template($controlhtml);
    }
    $controlhtml = AttrVal( $Name, 'MSwitch_Develop_Affected', $controlhtml );

    #### extrakt ersetzung
    my $extrakt = $controlhtml;
    $extrakt =~ s/\n/#/g;
    my $extrakthtml = $extrakt;

    # umstellen auf globales attribut !!!!!!
    my @translate = MSwitch_UI_TranslationRows('branches', $language, $Name, $controlhtml);

    $controlhtml =~ m/MS-cellhigh=(.*);/;
    my $cellhight       = $1 . "px";
    my $cellhightexpert = $1 . "px";
    my $cellhightdebug  = $1 . "px";

    $extrakthtml =~ m/<!-- start htmlcode -->(.*)/;
    $controlhtml = $1;
    $controlhtml =~ s/#/\n/g;

    # detailsatz in scalar laden
    my %savedetails = MSwitch_makeCmdHash($Name);

    my $detailhtml = "";

#####################################

    if ( $expertmode eq '1'
        && ReadingsVal( $Name, '.sortby', 'none' ) eq 'priority' )
    {
        #sortieren
        my $typ = "_priority";
        @affecteddevices = MSwitch_sort( $hash, $typ, @affecteddevices );
    }

    if ( ReadingsVal( $Name, '.sortby', 'none' ) eq 'show' ) {

        #sortieren
        my $typ = "_showreihe";
        @affecteddevices = MSwitch_sort( $hash, $typ, @affecteddevices );
    }

######################################class='block wide'
    if ( $devicemode eq "Dummy" && $selftrigger == 0 ) {
        $affecteddevices[0] = 'no_device';
    }
    my $sortierung = "";
    my $modify     = "";
    my $saveline   = "";
    my $IDsatz     = "";
    my $NAMEsatz   = "";
    my $PNAMEsatz  = "";
    my $ACTIONsatz = "";

    my $SET1PLAIN = "";
    my $SET1      = "";
    my $SET2      = "";

    my $AKTDEVICE     = "";
    my $COND1set1     = "";
    my $COND1check1   = "";
    my $COND2check2   = "";
    my $COND1set2     = "";
    my $EXECset1      = "";
    my $EXECset2      = "";
    my $DELAYset1     = "";
    my $DELAYset2     = "";
    my $REPEATset     = "";
    my $COMMENTset    = "";
    my $HELPpriority  = "";
    my $HELPonoff     = "";
    my $HELPcondition = "";
    my $HELPexit      = "";
    my $HELPtimer     = "";
    my $HELPrepeats   = "";
    my $HELPexeccmd   = "";
    my $HELPdelay     = "";

    if ( AttrVal( $Name, 'MSwitch_Help', "0" ) eq '1' ) {
        $HELPpriority =
"<input name='info' type='button' value='&#9432;' class='msw-context-help' onclick=\"hilfe('priority')\">";
        $HELPonoff =
"<input name='info' type='button' value='&#9432;' class='msw-context-help' onclick=\"hilfe('onoff')\">";
        $HELPcondition =
"<input name='info' type='button' value='&#9432;' class='msw-context-help' onclick=\"hilfe('condition')\">";
        $HELPexit =
"<input name='info' type='button' value='&#9432;' class='msw-context-help' onclick=\"hilfe('exit')\">";
        $HELPtimer =
"<input name='info' type='button' value='&#9432;' class='msw-context-help' onclick=\"hilfe('timer')\">";
        $HELPrepeats =
"<input name='info' type='button' value='&#9432;' class='msw-context-help' onclick=\"hilfe('repeats')\">";
        $HELPexeccmd =
"<input name='info' type='button' value='&#9432;' class='msw-context-help' onclick=\"hilfe('execcmd')\">";
        $HELPdelay =
"<input name='info' type='button' value='&#9432;' class='msw-context-help' onclick=\"hilfe('timer')\">";
    }

    if ( $affecteddevices[0] ne 'no_device' ) {
        #######################   sortierungsblock
        $sortierung = "";
        if ( $hash->{MSwitch_Init} ne 'define' ) {
            $sortierung .= "
			device actions sortby:
			<input type='hidden' id='affected' name='affected' size='40'  value ='"
              . ReadingsVal( $Name, '.Device_Affected', 'no_device' ) . "'>";

            my $select = ReadingsVal( $Name, '.sortby', 'none' );

            if ( $expertmode ne '1' && $select eq 'priority' ) {
                $select = 'none';
				
                readingsSingleUpdate( $hash, ".sortby", $select, 0 );
            }

            my $nonef     = "";
            my $priorityf = "";
            my $showf     = "";
            $nonef     = 'selected="selected"' if $select eq 'none';
            $priorityf = 'selected="selected"' if $select eq 'priority';
            $showf     = 'selected="selected"' if $select eq 'show';

            my $sort_none = $ui_text->{sort_none};
            my $sort_priority = $ui_text->{sort_priority};
            my $sort_show = $ui_text->{sort_show};
            $sortierung .=
'<select name="sort" id="sort" onchange="changesort()" ><option value="none" '
              . $nonef
               . '>' . $sort_none . '</option>';

            if ( $expertmode eq '1' ) {
                $sortierung .= '
                <option value="priority" '
                   . $priorityf . '>' . $sort_priority . '</option>';
            }
            $sortierung .=
              '<option value="show" ' . $showf . '>' . $sort_show . '</option>';
        }
#################################

        $saveline =
"<table width = '100%' border='0' class='block wide' id='MSwitchDetails' cellpadding='4' style='border-spacing:0px;' nm='MSwitch'>
			<tr class='even'><td>
			<input type='button'
			onclick='setTimeout(function() {
            formsubmit();}, 100);'
			value='modify Actions' >&nbsp;$sortierung
			</td></tr></table>
			";

##########################
        # $detailhtml .= $sortierung;
##########################

        my $alert;
        for (@affecteddevices) {
            $IDsatz     = "";
            $ACTIONsatz = "";
            $COND1set1  = "";
            $COND1set2  = "";
            $EXECset1   = "";
            $EXECset2   = "";
            $COMMENTset = "";



#$_ =~ s/\./\\./g;


            my $aktdevice = $_;
			#$aktdevice =~ s/\./point/g;
			
			
            my $nopoint   = $_;
           # 
			 my $nopointx   = $_;
			#$nopointx =~ s/\./\\./g;
            $alert = '';
            my @devicesplit = split( /-AbsCmd/, $_ );
            my $devicenamet = $devicesplit[0];
            my $re          = qr/$devicenamet/;

            # test auf nicht vorhandenes geraet

            my $found2 = grep( /^$devicenamet$/, @msgruppen );
            if ( $devicenamet ne "FreeCmd" && $found2 == 0 ) {
                my $foundnondev = grep( /^$devicenamet$/, @nondevices );

                if ( $foundnondev > 0 ) {
                    $alert =
'<span style="display:inline-block; padding: 4px; border:1px solid black; background: red;"> Dieses Device ist nicht vorhanden, Namenskorrektur noetig: ';
                    $alert .=
                      "<input style='display:none;' disabled name='' id ='ren1_"
                      . $aktdevice
                      . "' type='text' value='$devicenamet'>";
                    $alert .= "";
                    $alert .=
                        "<input name='' id ='ren2_"
                      . $aktdevice
                      . "' type='text' value=''>";
                    $alert .=
"&nbsp;<input name='' type='button' value='umbenennen' onclick=\"rename('"
                      . $aktdevice . "')\">";
                    $alert .= "</span>";
                    $cmdsatz{$devicenamet} =
                        $savedetails{ $aktdevice . '_on' } . " "
                      . $savedetails{ $aktdevice . '_off' };
                }

            }

            my $zusatz = "";
            my $add    = $devicenamet;
            if ( $devicenamet eq "MSwitch_Self" ) {
                $devicenamet = $Name;
                $zusatz      = "MSwitch_Self -> ";
                $add         = "MSwitch_Self";
            }

            if ( grep( /$re/, @msgruppen ) > 0 ) {

                my $gruppencmd = MSwitch_makegroupcmd( $hash, $devicenamet );
                $cmdsatz{$devicenamet} =
                  $gruppencmd . ' [FREECMD]:textfieldLong';
            }

            my $devicenumber = $devicesplit[1];
            my @befehlssatz  = '';
            if ( $devicenamet eq "FreeCmd" ) {
                $cmdsatz{$devicenamet} = '';
            }

            @befehlssatz = split( / /, $cmdsatz{$devicenamet} )if exists $cmdsatz{$devicenamet};

            ## optionen erzeugen
            my $option1html  = '';
            my $option2html  = '';
            my $selectedhtml = "";

            for (@befehlssatz)    #befehlssatz einfuegen
            {
                my @aktcmdset =
                  split( /:/, $_ );    # befehl von noarg etc. trennen
                $selectedhtml = "";
                next if !defined $aktcmdset[0];    #changed 19.06
                if ( $aktcmdset[0] eq $savedetails{ $aktdevice . '_on' } ) {
                    $selectedhtml = "selected=\"selected\"";
                }
                $option1html .=
"<option $selectedhtml value=\"$aktcmdset[0]\">$aktcmdset[0]</option>";
                $selectedhtml = "";
                if ( $aktcmdset[0] eq $savedetails{ $aktdevice . '_off' } ) {
                    $selectedhtml = "selected=\"selected\"";
                }
                $option2html .=
"<option $selectedhtml value=\"$aktcmdset[0]\">$aktcmdset[0]</option>";
            }

            $savedetails{ $aktdevice . '_onarg' } =~ s/#\[ti\]/~/g;
            $savedetails{ $aktdevice . '_offarg' } =~ s/#\[ti\]/~/g;
            $savedetails{ $aktdevice . '_onarg' } =~ s/#\[wa\]/|/g;     #neu
            $savedetails{ $aktdevice . '_offarg' } =~ s/#\[wa\]/|/g;    #neu
            $savedetails{ $aktdevice . '_onarg' } =~ s/#\[SR\]/|/g;
            $savedetails{ $aktdevice . '_offarg' } =~ s/#\[SR\]/|/g;
            $savedetails{ $aktdevice . '_onarg' } =~ s/#\[SR\]/|/g;     #neu
            $savedetails{ $aktdevice . '_offarg' } =~ s/#\[SR\]/|/g;    #neu

            my $dalias = '';
            if ( $devicenamet ne "FreeCmd" ) {
                $dalias = "(a: " . AttrVal( $devicenamet, 'alias', "no" ) . ")"
                  if AttrVal( $devicenamet, 'alias', "no" ) ne "no";
            }

            my $realname = '';
            if ( AttrVal( $Name, 'MSwitch_Debug', "0" ) eq '4' ) {
                $realname =
                    "<input id='' name='devicename"
                  . $nopoint
                  . "' size='20'  value ='"
                  . $_ . "'>";
            }
            else {
                $realname =
                    "<input type='$hidden' id='' name='devicename"
                  . $nopoint
                  . "' size='20'  value ='"
                  . $_ . "'>";
            }

            my $groupbutton = "";

            if ( grep( /$re/, @msgruppen ) > 0 ) {
                $groupbutton =
"<input type='button' id='' value='showdevices' onclick=\"javascript:showgroup('"
                  . $devicenamet
                  . "')\";>";
            }

            my $idfarbe = MSwitch_ID_Farbe($savedetails{ $aktdevice . '_id' });
            my $farbname = "<span class='mswitch-id-title' style='color:$idfarbe'>$zusatz $devicenamet</span>";
            my $farbalias = "<span class='mswitch-id-title' style='color:$idfarbe'>$dalias</span>";

            if ( $expertmode eq '1' ) {
                $NAMEsatz =
"$farbname $alert $realname&nbsp;&nbsp;$groupbutton&nbsp;&nbsp;$farbalias";

                #   $NAMEsatz ="$realname";

###################### priority

                my $aktfolge = $reihenfolgehtml;
                my $newname  = "reihe" . $nopoint;
                my $tochange =
"<option value='$savedetails{ $aktdevice . '_priority' }'>$savedetails{ $aktdevice . '_priority' }</option>";
                my $change =
"<option selected value='$savedetails{ $aktdevice . '_priority' }'>$savedetails{ $aktdevice . '_priority' }</option>";
                $aktfolge =~ s/reihe/$newname/g;
                $aktfolge =~ s/$tochange/$change/g;
                $IDsatz = "priority: " . $aktfolge . "&nbsp;";

                # ende
                # show
                # showfolgehtml

                $aktfolge = $showfolgehtml;
                $newname  = "showreihe" . $nopoint;
                $tochange =
"<option value='$savedetails{ $aktdevice . '_showreihe' }'>$savedetails{ $aktdevice . '_showreihe' }</option>";
                $change =
"<option selected value='$savedetails{ $aktdevice . '_showreihe' }'>$savedetails{ $aktdevice . '_showreihe' }</option>";
                $aktfolge =~ s/showreihe/$newname/g;
                $aktfolge =~ s/$tochange/$change/g;
                $IDsatz .= "displaysequence: " . $aktfolge . "&nbsp;"
                  if ( $hash->{MSwitch_Init} ne 'define' );
####
                # ID
                $aktfolge = $idfolgehtml;
                $aktfolge =~ s/MS-IDSELECT-COLOR/$idfarbe/g;
                $newname  = "idreihe" . $nopoint;
                $tochange =
"<option value='$savedetails{ $aktdevice . '_id' }'";
                $change =
"<option selected value='$savedetails{ $aktdevice . '_id' }'";
                $aktfolge =~ s/idreihe/$newname/g;
                $aktfolge =~ s/$tochange/$change/g;
                $IDsatz .= "ID: " . $aktfolge;

                $aktfolge = $hidehtml;
                $newname  = "hidecmd" . $nopoint;
                $tochange =
                  "<option value='$savedetails{ $aktdevice . '_hidecmd' }'>";
                $change =
"<option selected value='$savedetails{ $aktdevice . '_hidecmd' }'>";
                $aktfolge =~ s/hidecmd/$newname/g;
                $aktfolge =~ s/$tochange/$change/g;
                $IDsatz .= "hide display: " . $aktfolge . "&nbsp;"
                  if ( $hash->{MSwitch_Init} ne 'define' );

                # ende
            }
            else {    #$devicenamet
                $NAMEsatz =
"$farbname $alert $realname&nbsp;&nbsp;$groupbutton&nbsp;&nbsp;$farbalias";

                #$PNAMEsatz ="$devicenamet";

                my $aktfolge = $showfolgehtml;
                my $newname  = "showreihe" . $nopoint;
                my $tochange =
"<option value='$savedetails{ $aktdevice . '_showreihe' }'>$savedetails{ $aktdevice . '_showreihe' }</option>";
                my $change =
"<option selected value='$savedetails{ $aktdevice . '_showreihe' }'>$savedetails{ $aktdevice . '_showreihe' }</option>";
                $aktfolge =~ s/showreihe/$newname/g;
                $aktfolge =~ s/$tochange/$change/g;
                $IDsatz .= "displaysequence: " . $aktfolge . "&nbsp;"
                  if ( $hash->{MSwitch_Init} ne 'define' );

                $aktfolge = $hidehtml;
                $newname  = "hidecmd" . $nopoint;
                $tochange =
                  "<option value='$savedetails{ $aktdevice . '_hidecmd' }'>";
                $change =
"<option selected value='$savedetails{ $aktdevice . '_hidecmd' }'>";
                $aktfolge =~ s/hidecmd/$newname/g;
                $aktfolge =~ s/$tochange/$change/g;
                $IDsatz .= "hide display: " . $aktfolge . "&nbsp;"
                  if ( $hash->{MSwitch_Init} ne 'define' );

            }

##### bis hier ok hier ist nach ueberschrift
##### kommentare
            my $noschow = "style=\"display:none\"";
            if ( AttrVal( $Name, 'MSwitch_Comments', "0" ) eq '1' ) {
                $noschow = '';
            }

            #kommentar
            if ( AttrVal( $Name, 'MSwitch_Comments', "0" ) eq '1' ) {
                my @a = split( /\n/, $savedetails{ $aktdevice . '_comment' } );
                my $lines = @a;
                $lines = 3 if $lines == 0;

                $COMMENTset =
"<br><table><tr><td>&nbsp;</td><td width=100%><center><textarea rows=\"$lines\" style=\"width:97%;\"  id='cmdcomment"
                  . $_
                  . "1' name='cmdcomment"
                  . $nopoint . "'>"
                  . $savedetails{ $aktdevice . '_comment' }
                  . "</textarea></td><td>&nbsp</td></tr></table><br>";
            }

            if ( $devicenamet ne 'FreeCmd' ) {

                $SET1PLAIN = "<table border=0>";
                $SET1PLAIN .=
                    "<tr><td id='"
                  . $_
                  . "_plain1'>CMD1: "
                  . $savedetails{ $aktdevice . '_on' } . " "
                  . $savedetails{ $aktdevice . '_onarg' }
                  . "</td></tr>";
                $SET1PLAIN .=
                    "<tr><td id='"
                  . $_
                  . "_plain2'>CMD2: "
                  . $savedetails{ $aktdevice . '_off' } . " "
                  . $savedetails{ $aktdevice . '_offarg' }
                  . "</td></tr>";
                $SET1PLAIN .= "</table>";

                # nicht freecmd
                $SET1 = "<table width='100%' border ='0'><tr>
					<td nowrap>&nbsp;Set<select class=\"devdetails2\" id='"
                  . $_
                  . "_on' name='cmdon"
                  . $nopoint
                  . "' onchange=\"javascript:
				  activate(document.getElementById('"
                  . $_
                  . "_on').value, '"
                  . $_
                  . "_on_sel', '"
                  . $cmdsatz{$devicenamet}
                  . "', 'cmdonopt"
                  . $_ . "1')
				  \" >
					<option value='no_action'>no_action</option>" . $option1html . "</select>
					</td>";

                $SET1 .=
                    "<td><input type='$hidden' id='cmdseton"
                  . $_
                  . "' name='cmdseton"
                  . $nopoint
                  . "' size='30'  value ='"
                  . $cmdsatz{$devicenamet} . "'>
					<input type='$hidden' id='cmdonopt"
                  . $_
                  . "1' name='cmdonopt"
                  . $nopoint
                  . "' size='30'  value ='"
                  . $savedetails{ $aktdevice . '_onarg' } . "'>
					  </td>
					  <td nowrap id='" . $_ . "_on_sel'></td>
					  <td nowrap id='" . $_ . "_on_sel_widget'></td>
					  
					  ";

                if ( AttrVal( $Name, 'MSwitch_use_WebWidgets', $webwidget ) ==
                    1 )
                {
                    $SET1 .=
                        "<td  align='right' width='100%'><input id='"
                      . $_
                      . "_on_sel_but' type='button' value='Widget/Text' onclick='javascript: changeinput(\""
                      . $_
                      . "_on_sel\",\"cmdonopt"
                      . $_
                      . "1\",\""
                      . $cmdsatz{$devicenamet} . "\",\""
                      . $_
                      . "_on\")''>&nbsp;</td>";
                }
                else {
                    $SET1 .= "<td width='100%'></td>";
                }

                $SET1 .= " </tr></table>
					  ";
            }
            else {
                # freecmd
                $SET1PLAIN = "<table border=0>";
                my $onlenght  = length $savedetails{ $aktdevice . '_onarg' };
                my $offlenght = length $savedetails{ $aktdevice . '_offarg' };
                if ( $onlenght > $codelenght ) {
                    $SET1PLAIN .=
                        "<tr><td cut ='"
                      . $codelenght
                      . "' text='CMD1: long code - press info for more details' id='"
                      . $_
                      . "_plain1'>CMD1: long code - press info for more details</td></tr>";
                }
                else {
                    $SET1PLAIN .=
                        "<tr><td cut ='"
                      . $codelenght
                      . "' text='CMD1: long code - press info for more details' id='"
                      . $_
                      . "_plain1'>CMD1: "
                      . $savedetails{ $aktdevice . '_on' } . " "
                      . $savedetails{ $aktdevice . '_onarg' }
                      . "</td></tr>";
                }
                if ( $offlenght > $codelenght ) {
                    $SET1PLAIN .=
                        "<tr><td cut ='"
                      . $codelenght
                      . "' text='CMD1: long code - press info for more details' id='"
                      . $_
                      . "_plain1'>CMD2: long code - press info for more details</td></tr>";
                }
                else {
                    $SET1PLAIN .=
                        "<tr><td cut ='"
                      . $codelenght
                      . "' text='CMD1: long code - press info for more details' id='"
                      . $_
                      . "_plain2'>CMD2: "
                      . $savedetails{ $aktdevice . '_off' } . " "
                      . $savedetails{ $aktdevice . '_offarg' }
                      . "</td></tr>";
                }
                $SET1PLAIN .= "</table>";

               # $savedetails{ $aktdevice . '_onarg' } =~ s/'/&#039/g;
                $SET1 =
"<textarea onclick=\"javascript: checklines(id+'$_')\" rows='10' id='cmdonopt' style=\"width:97%;\" "
                  . $_
                  . "1' name='cmdonopt"
                  . $nopoint . "'>"
                  . $savedetails{ $aktdevice . '_onarg' }
                  . "</textarea>";

                $SET1 .=
                    "<input type='$hidden' id='"
                  . $_
                  . "_on' name='cmdon"
                  . $nopoint
                  . "' size='20'  value ='cmd'>";
                $SET1 .=
                    "<input type='$hidden' id='cmdseton"
                  . $_
                  . "' name='cmdseton"
                  . $nopoint
                  . "' size='20'  value ='cmd'>";
                $SET1 .=
                    "<span  style='text-align: left;' class='col2' nowrap id='"
                  . $_
                  . "_on_sel'>	</span>			  ";
            }

########################
## block off #$devicename

            if ( $devicenamet ne 'FreeCmd' ) {
                $SET2 = "<table width='100%' border ='0'><tr><td nowrap>
						&nbsp;Set <select class=\"devdetails2\" id='"
                  . $_
                  . "_off' name='cmdoff"
                  . $nopoint
                  . "' onchange=\"javascript: activate(document.getElementById('"
                  . $_
                  . "_off').value,'"
                  . $_
                  . "_off_sel','"
                  . $cmdsatz{$devicenamet}
                  . "','cmdoffopt"
                  . $_
                  . "1')\" >
						<option value='no_action'>no_action</option>" . $option2html . "</select>
						</td>";

                $SET2 .= "	<td>
						<input type='$hidden' id='cmdsetoff"
                  . $_
                  . "' name='cmdsetoff"
                  . $nopoint
                  . "' size='10'  value ='"
                  . $cmdsatz{$devicenamet} . "'>
						<input type='$hidden'   id='cmdoffopt"
                  . $_
                  . "1' name='cmdoffopt"
                  . $nopoint
                  . "' size='10' value ='"
                  . $savedetails{ $aktdevice . '_offarg' } . "'>
                      </td>
					  <td valign='middle' nowrap id='" . $_ . "_off_sel' ></td>
					  <td nowrap id='" . $_ . "_off_sel_widget'></td>
					  ";

                if ( AttrVal( $Name, 'MSwitch_use_WebWidgets', $webwidget ) ==
                    1 )
                {
                    $SET2 .=
                        "<td  align='right' width='100%'><input id='"
                      . $_
                      . "_off_sel_but' type='button' value='Widget/Text' onclick='javascript: changeinput(\""
                      . $_
                      . "_off_sel\",\"cmdoffopt"
                      . $_
                      . "1\",\""
                      . $cmdsatz{$devicenamet} . "\",\""
                      . $_
                      . "_off\")''>&nbsp;</td>";
                }
                else {
                    $SET2 .= "	<td width='100%'></td>";
                }

                $SET2 .= "</tr> </table>
					  ";

                if ( $debugmode eq '1' || $debugmode eq '3' ) {

                    $MSTEST1 =
                        "<input name='info' name='TestCMD"
                      . $_
                      . "' id='TestCMD"
                      . $_
                      . "'type='button' value='test comand' onclick=\"javascript: testcmd('cmdon$nopoint','$devicenamet','cmdonopt$nopoint',document.querySelector('#checkon"
                      . $_
                      . "').value )\">";

                    $MSTEST2 =
                        "<input name='info' name='TestCMD"
                      . $_
                      . "' id='TestCMD"
                      . $_
                      . "'type='button' value='test comand' onclick=\"javascript: testcmd('cmdoff$nopoint','$devicenamet','cmdoffopt$nopoint',document.querySelector('#checkoff"
                      . $_
                      . "').value )\">";

                }
            }
            else {
               # $savedetails{ $aktdevice . '_offarg' } =~ s/'/&#039/g;

                $SET2 =
"<textarea onclick=\"javascript: checklines(id+'$_')\" rows='10' id='cmdoffopt' style=\"width:97%;\""
                  . $_
                  . "1' name='cmdoffopt"
                  . $_ . "'
							>" . $savedetails{ $aktdevice . '_offarg' } . "</textarea>
							<span style='text-align: left;' class='col2' nowrap id='" . $_
                  . "_off_sel' ></span>
							<input type='$hidden' id='"
                  . $_
                  . "_off' name='cmdoff"
                  . $_
                  . "' size='20'  value ='cmd'></td>
							<td  class='col2' nowrap>
							<input type='$hidden' id='cmdsetoff"
                  . $_
                  . "' name='cmdsetoff"
                  . $_
                  . "' size='20'  value ='cmd'>";

                if ( $debugmode eq '1' || $debugmode eq '3' ) {

                    $MSTEST1 =
                        "<input name='info' name='TestCMD"
                      . $_
                      . "' id='TestCMD"
                      . $_
                      . "'type='button' value='test comand' onclick=\"javascript: testcmd('cmdonopt$nopoint','$devicenamet','not_in_use',document.querySelector('#checkon"
                      . $_
                      . "').value )\">";

                    $MSTEST2 =
                        "<input name='info' name='TestCMD"
                      . $_
                      . "' id='TestCMD"
                      . $_
                      . "'type='button' value='test comand' onclick=\"javascript: testcmd('cmdoffopt$nopoint','$devicenamet','not_in_use',document.querySelector('#checkoff"
                      . $_
                      . "').value )\">";

                }
            }

            $COND1set1 =
"&nbsp;condition: <input class=\"devdetails\" type='text' id='conditionon"
              . $_
              . "' name='conditionon"
              . $nopoint
              . "' size='55' value ='"
              . $savedetails{ $aktdevice . '_conditionon' }
              . "' onClick=\"javascript:bigwindow(this.id,'',1);\">";

            my $exit1 = '';
            $exit1 = 'checked'
              if ( defined $savedetails{ $aktdevice . '_exit1' }
                && $savedetails{ $aktdevice . '_exit1' } eq '1' );

            if ( $expertmode eq '1' ) {
                $EXECset1 =
                    "<input type=\"checkbox\" $exit1 name='exit1"
                  . $nopoint
                  . "' /> execute and exit if applies";
            }
            else {
                $EXECset1 .=
                  "<input hidden type=\"checkbox\" $exit1 name='exit1"
                  . $nopoint . "' /> ";
            }

            if (   AttrVal( $Name, 'MSwitch_Debug', "0" ) eq '1'
                || AttrVal( $Name, 'MSwitch_Debug', "0" ) eq '3' )
            {
                $COND1check1 =
"<input name='info' type='button' value='check condition' onclick=\"javascript: checkcondition('conditionon"
                  . $_
                  . "',document.querySelector('#checkon"
                  . $_
                  . "').value)\"> with \$EVENT=<select id = \"checkon"
                  . $_
                  . "\" name=\"checkon"
                  . $_ . "\">"
                  . $optiongeneral
                  . "</select>";
            }

            #$aktdevicename
            #alltriggers

            $COND1set2 .=
"&nbsp;condition: <input class=\"devdetails\" type='text' id='conditionoff"
              . $_
              . "' name='conditionoff"
              . $nopoint
              . "' size='55' value ='"
              . $savedetails{ $aktdevice . '_conditionoff' }
              . "' onClick=\"javascript:bigwindow(this.id,'',1);\">";

            my $exit2 = '';
            $exit2 = 'checked'
              if ( defined $savedetails{ $aktdevice . '_exit2' }
                && $savedetails{ $aktdevice . '_exit2' } eq '1' );
            if ( $expertmode eq '1' ) {
                $EXECset2 =
                    "<input type=\"checkbox\" $exit2 name='exit2"
                  . $nopoint
                  . "' /> execute and exit if applies";
            }
            else {
                $EXECset2 .=
                  "<input hidden type=\"checkbox\" $exit2 name='exit1"
                  . $nopoint . "' /> ";
            }

            if (   AttrVal( $Name, 'MSwitch_Debug', "0" ) eq '1'
                || AttrVal( $Name, 'MSwitch_Debug', "0" ) eq '3' )
            {
                $COND2check2 =
"<input name='info' type='button' value='check condition' onclick=\"javascript: checkcondition('conditionoff"
                  . $_
                  . "',document.querySelector('#checkoff"
                  . $_
                  . "').value)\"> with \$EVENT=<select id = \"checkoff"
                  . $_
                  . "\" name=\"checkoff"
                  . $_ . "\">"
                  . $optiongeneral
                  . "</select>";
            }

            #### zeitrechner    ABSATZ UAF NOTWENDIGKEIT PRUeF
            my $delaym = 0;
            my $delays = 0;
            my $delayh = 0;
            my $timestroff;
            my $testtimestroff = $savedetails{ $aktdevice . '_timeoff' };
            $timestroff = $savedetails{ $aktdevice . '_timeoff' };
            my $timestron;
            my $testtimestron = $savedetails{ $aktdevice . '_timeon' };
            $timestron = $savedetails{ $aktdevice . '_timeon' };
            #########################################

            $DELAYset1 = "<select id = '' name='onatdelay" . $nopoint . "'>";

            my $se11    = '';
            my $sel2    = '';
            my $sel3    = '';
            my $sel4    = '';
            my $sel5    = '';
            my $sel6    = '';
            my $testkey = $aktdevice . '_delaylaton';

            $se11 = 'selected'
              if ( $savedetails{ $aktdevice . '_delayaton' } eq "delay1" );
            $sel2 = 'selected'
              if ( $savedetails{ $aktdevice . '_delayaton' } eq "delay0" );
            $sel5 = 'selected'
              if ( $savedetails{ $aktdevice . '_delayaton' } eq "delay2" );
            $sel4 = 'selected'
              if ( $savedetails{ $aktdevice . '_delayaton' } eq "at0" );
            $sel3 = 'selected'
              if ( $savedetails{ $aktdevice . '_delayaton' } eq "at1" );
            $sel6 = 'selected'
              if ( $savedetails{ $aktdevice . '_delayaton' } eq "at2" );

            $DELAYset1 .=
"<option $se11 value='delay1'>delay with Cond-check immediately and delayed:</option>";
            $DELAYset1 .=
"<option $sel2 value='delay0'>delay with Cond-check immediately only:</option>";
            $DELAYset1 .=
"<option $sel5 value='delay2'>delay with Cond-check delayed only:</option>";
            $DELAYset1 .=
"<option $sel4 value='at0'>at with Cond-check immediately and delayed:</option>";
            $DELAYset1 .=
"<option $sel3 value='at1'>at with Cond-check immediately only:</option>";
            $DELAYset1 .=
"<option $sel6 value='at0'>at with Cond-check delayed only:</option>";
            $DELAYset1 .=
              "	</select><input type='text' class=\"devdetails\" id='timeseton"
              . $_
              . "' name='timeseton"
              . $nopoint
              . "' size='15' value ='"
              . $timestron . "'>";

            if ( $expertmode eq '1' ) {
                $savedetails{ $aktdevice . '_countdownon' } =~ s/undefined//g;
                $DELAYset1 .=
"&nbsp;&nbsp;readingname(ident): <input type='text' class=\"devdetails\" id='countdownon"
                  . $nopoint
                  . "' name='countdownon"
                  . $nopoint
                  . "' size='15' value ='"
                  . $savedetails{ $aktdevice . '_countdownon' } . "'>";
            }

            $DELAYset2 = "<select id = '' name='offatdelay" . $nopoint . "'>";
            $se11      = '';
            $sel2      = '';
            $sel3      = '';
            $sel4      = '';
            $sel5      = '';
            $sel6      = '';
            $testkey   = $aktdevice . '_delaylatoff';

            $se11 = 'selected'
              if ( $savedetails{ $aktdevice . '_delayatoff' } eq "delay1" );
            $sel2 = 'selected'
              if ( $savedetails{ $aktdevice . '_delayatoff' } eq "delay0" );
            $sel5 = 'selected'
              if ( $savedetails{ $aktdevice . '_delayatoff' } eq "delay2" );
            $sel4 = 'selected'
              if ( $savedetails{ $aktdevice . '_delayatoff' } eq "at0" );
            $sel3 = 'selected'
              if ( $savedetails{ $aktdevice . '_delayatoff' } eq "at1" );
            $sel6 = 'selected'
              if ( $savedetails{ $aktdevice . '_delayatoff' } eq "at2" );

            $DELAYset2 .=
"<option $se11 value='delay1'>delay with Cond-check immediately and delayed:</option>";
            $DELAYset2 .=
"<option $sel2 value='delay0'>delay with Cond-check immediately only:</option>";
            $DELAYset2 .=
"<option $sel5 value='delay2'>delay with Cond-check delayed only:</option>";
            $DELAYset2 .=
"<option $sel4 value='at0'>at with Cond-check immediately and delayed:</option>";
            $DELAYset2 .=
"<option $sel3 value='at1'>at with Cond-check immediately only:</option>";
            $DELAYset2 .=
"<option $sel6 value='at0'>at with Cond-check delayed only:</option>";
            $DELAYset2 .=
              "</select><input type='text' class=\"devdetails\" id='timesetoff"
              . $nopoint
              . "' name='timesetoff"
              . $nopoint
              . "' size='15' value ='"
              . $timestroff . "'>";

            if ( $expertmode eq '1' ) {
                $savedetails{ $aktdevice . '_countdownoff' } =~ s/undefined//g;
                $DELAYset2 .=
"&nbsp;&nbsp;readingname(ident): <input type='text' class=\"devdetails\" id='countdownoff"
                  . $nopoint
                  . "' name='countdownoff"
                  . $nopoint
                  . "' size='15' value ='"
                  . $savedetails{ $aktdevice . '_countdownoff' } . "'>";
            }

            if ( $expertmode eq '1' ) {
                $REPEATset =
"Repeats: <input type='text' id='repeatcount' name='repeatcount"
                  . $nopoint
                  . "' size='10' value ='"
                  . $savedetails{ $aktdevice . '_repeatcount' } . "'>
						&nbsp;&nbsp
						Repeatdelay in sec:
						<input type='text' id='repeattime' name='repeattime"
                  . $nopoint
                  . "' size='10' value ='"
                  . $savedetails{ $aktdevice . '_repeattime' } . "'> ";

                my $recon = '';
                $recon = 'checked'
                  if ( defined $savedetails{ $aktdevice . '_repeatcondition' }
                    && $savedetails{ $aktdevice . '_repeatcondition' } eq '1' );

                $REPEATset .=
                    "<input type=\"checkbox\" $recon name='repeatcond"
                  . $nopoint
                  . "' />&nbsp;with Cond-check";

            }

            $ACTIONsatz =
                "<input name='info' class=\"randomidclass\" id=\"add_action1_"
              . rand(1000000)
              . "\" type='button' value='add action' onclick=\"javascript: addevice('$add')\">";

            $ACTIONsatz .=
                "&nbsp;<input name='info' id=\"del_action1_"
              . rand(1000000)
              . "\" class=\"randomidclass\" type='button' value='delete action' onclick=\"javascript: deletedevice('$_')\">";

######################################## neu ##############################################
            if ( $controlhtml =~ /class='block wide msw-branch-editor'/ ) {
                ($IDsatz, $SET1, $SET2, $COND1set1, $COND1set2, $EXECset1, $EXECset2, $DELAYset1, $DELAYset2, $REPEATset) =
                    MSwitch_Modern_Branch_Fields($language,
                        $IDsatz, $SET1, $SET2, $COND1set1, $COND1set2, $EXECset1, $EXECset2, $DELAYset1, $DELAYset2, $REPEATset);
            }
            my $controlhtmldevice = $controlhtml;

            # ersetzung in steuerdatei

            $controlhtmldevice =~ s/MS-AKTDEVICE/$aktdevice/g;

            # MS-IDSATZ ... $IDsatz
            $controlhtmldevice =~ s/MS-IDSATZ/$IDsatz/g;

            # MS-NAMESATZ ... $NAMEsatz

            #$NAMEsatz =~ s/&nbsp;/ /g;

            $controlhtmldevice =~ s/MS-NAMESATZ/$NAMEsatz/g;

            #$controlhtmldevice =~ s/MS-PNAMESATZ/$PNAMEsatz/g;

            # MS-ACTIONSATZ ... $ACTIONsatz
            $controlhtmldevice =~ s/MS-ACTIONSATZ/$ACTIONsatz/g;

            # MS-ACTIONSATZ ... $ACTIONsatz

            # MS-SET1PLAIN ... $SET1
            $controlhtmldevice =~ s/MS-SET1PLAIN/$SET1PLAIN/g;

            #$controlhtmldevice =~ s/MS-SET2/$SET2/g;

            # MS-SET1 ... $SET1
            $controlhtmldevice =~ s/MS-SET1/$SET1/g;
            $controlhtmldevice =~ s/MS-SET2/$SET2/g;

            # MS-COND ... $COND1set
            $controlhtmldevice =~ s/MS-COND1/$COND1set1/g;
            $controlhtmldevice =~ s/MS-COND2/$COND1set2/g;

            # MS-EXEC ... $EXECset1
            $controlhtmldevice =~ s/MS-EXEC1/$EXECset1/g;
            $controlhtmldevice =~ s/MS-EXEC2/$EXECset2/g;

            # MS-DELAY1 ... $DELAYset1
            $controlhtmldevice =~ s/MS-DELAYset1/$DELAYset1/g;
            $controlhtmldevice =~ s/MS-DELAYset2/$DELAYset2/g;

            # MS-REPEATset  $REPEATset
            $controlhtmldevice =~ s/MS-REPEATset/$REPEATset/g;

            #$COMMENTsatz	$MSComment
            $controlhtmldevice =~ s/MS-COMMENTset/$COMMENTset/g;
            $controlhtmldevice =~ s/MS-CONDCHECK1/$COND1check1/g;
            $controlhtmldevice =~ s/MS-CONDCHECK2/$COND2check2/g;
            $controlhtmldevice =~ s/MS-TEST-1/$MSTEST1/g;
            $controlhtmldevice =~ s/MS-TEST-2/$MSTEST2/g;
            #####
            #zellenhoehe

            if ( $expertmode eq '0' ) {
                $cellhightexpert = "0px";
            }
            if ( AttrVal( $Name, 'MSwitch_Debug', "0" ) ne '1' ) {
                $cellhightdebug = "0px";
            }

            $controlhtmldevice =~ s/MS-cellhighstandart/$cellhight/g;
            $controlhtmldevice =~ s/MS-cellhighexpert/$cellhightexpert/g;
            $controlhtmldevice =~ s/MS-cellhighdebug/$cellhightdebug/g;

            #$controlhtmldevice =~ s/MS-CONDCHECK2/$COND2check2/g;
            #MS-cellhigh
            #MS-cellhighexpert
            #MS-cellhighdebug
            #HELPcondition
            if ( $expertmode ne '1' ) {
                $HELPexit    = "";
                $HELPrepeats = "";
                $HELPexeccmd = "";
            }
            $controlhtmldevice =~ s/MS-HELPpriority/$HELPpriority/g;
            $controlhtmldevice =~ s/MS-HELPonoff/$HELPonoff/g;
            $controlhtmldevice =~ s/MS-HELPcondition/$HELPcondition/g;
            $controlhtmldevice =~ s/MS-HELPexit/$HELPexit/g;
            $controlhtmldevice =~ s/MS-HELPtimer/$HELPtimer/g;
            $controlhtmldevice =~ s/MS-HELPrepeats/$HELPrepeats/g;
            $controlhtmldevice =~ s/MS-HELPexeccmd/$HELPexeccmd/g;
            $controlhtmldevice =~ s/MS-HELPdelay/$HELPdelay/g;

            my $aktpriority = $savedetails{ $aktdevice . '_showreihe' };
            my $aktid       = $savedetails{ $aktdevice . '_id' };

            if ( grep { $_ eq $aktpriority } @hidecmds ) {
                $noshow++;
                $detailhtml .=
"<div t='1' id='MSwitchWebTR' nm='$hash->{NAME}' idnumber='$aktid' name ='noshow' cellpadding='0' style='display: none;border-spacing:0px;'>"
                  . $controlhtmldevice
                  . "</div>";
            }
            else {

                if ( $savedetails{ $aktdevice . '_hidecmd' } eq "1" ) {
                    $noshow++;
                    $detailhtml .=
"<div t='1' id='MSwitchWebTR' nm='$hash->{NAME}' idnumber='$aktid' name ='noshow' cellpadding='0' style='display: none;border-spacing:0px;'>"
                      . $controlhtmldevice
                      . "</div>";
                }
                else {
                    $detailhtml .=
"<div t='1' id='MSwitchWebTR' nm='$hash->{NAME}' name ='noshow' idnumber='$aktid' cellpadding='0' style='display: block;border-spacing:0px;'>"
                      . $controlhtmldevice
                      . "</div>";
                }
            }

            # javazeile fuer uebergabe erzeugen
            $javaform = $javaform . "
			
			
			akd = '$nopoint';
			akd = akd.replace(/\\./,'\\\\.');
			
			devices += \$(\"[name=devicename\"+akd+\"]\").val();
			devices += '#[DN]'; 

			change = \$(\"[name=cmdon\"+akd+\"]\").val();
			devices += change+'#[NF]';

			change= \$(\"[name=cmdoff\"+akd+\"]\").val();
			devices += change+'#[NF]';
			change = \$(\"[name=cmdonopt\"+akd+\"]\").val();

			devices += change+'#[NF]';
			
			change = \$(\"[name=cmdoffopt\"+akd+\"]\").val();
			devices += change+'#[NF]';

			devices = devices.replace(/\\|/g,'#[SR]');
			devices += \$(\"[name=onatdelay\"+akd+\"]\").val();
			devices += '#[NF]';
			devices += \$(\"[name=offatdelay\"+akd+\"]\").val();
			devices += '#[NF]';

			delay1 = \$(\"[name=timesetoff\"+akd+\"]\").val();
			devices += delay1+'#[NF]';
			delay2 = \$(\"[name=timeseton\"+akd+\"]\").val();
			devices += delay2+'#[NF]';
			
			change = \$(\"[name=conditionon\"+akd+\"]\").val();
			change = change.replace(/\\|/g,'(DAYS)');
			devices1 = change;
			
			change = \$(\"[name=conditionoff\"+akd+\"]\").val();
			change = change.replace(/\\|/g,'(DAYS)');
			devices2 = change;

			if(typeof(devices2)==\"undefined\"){devices2=\"\"}
			
			devices += devices1+'#[NF]';
			devices += devices2;
			devices += '#[NF]';
			devices3 = \$(\"[name=repeatcount\"+akd+\"]\").val();
			devices += devices3;
			devices += '#[NF]';
			devices += \$(\"[name=repeattime\"+akd+\"]\").val();
			devices += '#[NF]';
			devices += \$(\"[name=reihe\"+akd+\"]\").val();
			devices += '#[NF]';
			devices += \$(\"[name=idreihe\"+akd+\"]\").val();
			devices += '#[NF]';
			devices += \$(\"[name=cmdcomment\"+akd+\"]\").val();
			devices += '#[NF]';
			devices += \$(\"[name=exit1\"+akd+\"]\").prop(\"checked\") ? \"1\":\"0\";
			devices += '#[NF]';
			devices += \$(\"[name=exit2\"+akd+\"]\").prop(\"checked\") ? \"1\":\"0\";
			devices += '#[NF]';
			devices += \$(\"[name=showreihe\"+akd+\"]\").val();
			devices += '#[NF]';
			devices += \$(\"[name=hidecmd\"+akd+\"]\").val();
			devices += '#[NF]';
			testfeld = \$(\"[name=repeatcond\"+akd+\"]\").prop(\"checked\") ? \"1\":\"0\";
			devices += testfeld;
			testfeld1=\$(\"[name=countdownon\"+akd+\"]\").val();
			devices += '#[NF]';
			devices += testfeld1;
			testfeld2=\$(\"[name=countdownoff\"+akd+\"]\").val();
			devices += '#[NF]';
			devices += testfeld2;
			devices += '#[DN]';
	
			";
        }

        $modify =
"<table width = '100%' border='0' class='block wide' name ='noshowtask' id='MSwitchDetails' cellpadding='4' style='border-spacing:0px;' nm='MSwitch'>
			<tr class='even' ><td><br>
			<input type='button' value='edit all' onclick='javascript: editall() '>
			&nbsp;
			<input type='button' value='close all' onclick='javascript: closeall() '>
			&nbsp;
		
			<input type='button' id='aw_show' value='show hidden cmds ($noshow)' >
			&nbsp;
			<input type='button' id='aw_showid' value='show IDs' >
			&nbsp;
			<input type='text' id='aw_showid1' size=\"8\" value='' >
			
			<br>&nbsp;
			</td></tr>
			</table><br>
			";

        {
            # Die alte Auswahl bleibt fuer die vorhandene MSwitch_Web.js im DOM.
            # Nur die sichtbare Bedienung wird durch die Filterbuttons ersetzt.
            my $idfilterhtml = <<'MSW_IDFILTER_HTML';
<style type="text/css">
#aw_showid, #aw_showid1 { display:none !important; }
#mswitch-id-filter { display:inline-flex; flex-wrap:wrap; align-items:center; gap:4px; vertical-align:baseline; }
#mswitch-id-filter input[type="button"] { font-weight:normal !important; border-radius:0 !important; cursor:pointer; }
#mswitch-id-filter input[type="button"][aria-pressed="true"] {
    border-color:currentColor !important;
    background-color:#e8e8e8 !important;
    background-color:color-mix(in srgb, currentColor 14%, white) !important;
}
div.mswitch-id-filter-hidden { display:none !important; }
div.mswitch-id-filter-match { display:block !important; }
</style>
<span>ID:&nbsp;</span><span id="mswitch-id-filter" role="group" aria-label="ID filter"></span>
<br>&nbsp;
MSW_IDFILTER_HTML
            my $filterlabel = MSwitch_Modern_Escape($ui_text->{filter_aria});
            $idfilterhtml =~ s/aria-label="ID filter"/aria-label="$filterlabel"/;
            $modify =~ s{<br>&nbsp;}{$idfilterhtml};
        }

        $detailhtml = $modify . $detailhtml . $saveline;
    }

    #textersetzung
    # MSW_UI_EXTERNAL_LANGUAGES: neue Sprachen nur sichtbare Beschriftungen uebersetzen.
    if ($language ne 'DE' && $language ne 'EN') {
        $detailhtml = MSwitch_UI_TranslateHTML($detailhtml, \@translate);
    } else {
        for (@translate) {
            my ( $wert1, $wert2 ) = split( /->/, $_ );
            $detailhtml =~ s/$wert1/$wert2/g;
        }
    }

    # Dieselbe Bedingung wie beim Aufbau der originalen Befehlszweige.
    if (($affecteddevices[0] // 'no_device') eq 'no_device'
        && AttrVal($Name, 'MSwitch_Modul_Mode', '0') ne '1') {
        my $dummy_disabled = $devicemode eq 'Dummy' && $selftrigger == 0;
        my $key = $dummy_disabled ? 'branches_unavailable_dummy' : 'branches_unavailable';
        my $hint = $ui_text->{$key};
        if (!defined($hint) || $hint eq '' || $hint eq "[$key]") {
            if ($dummy_disabled) {
                $hint = $language eq 'DE' ? 'Im Dummy-Modus sind Befehlszweige erst bei aktiviertem Selbsttrigger verfuegbar.'
                    : 'In Dummy mode, command branches are available once the self-trigger is enabled.';
            } else {
                $hint = $language eq 'DE' ? 'Bitte zuerst unter Geraete verwalten mindestens ein Geraet auswaehlen und speichern. Danach sind die Befehlszweige verfuegbar.'
                    : 'First select and save at least one device under Manage devices. Command branches will then be available.';
            }
        }
        $hint = MSwitch_Modern_Escape($hint);
        $detailhtml .= "<div class='msw-modern-empty-note' role='note'>$hint</div>";
    }
    # ende kommandofelder
	
####################

	my $triggercondition = MSwitch_Load_Tcond($hash);
	
	# optimieren für html darstellung
	
	$triggercondition =~ s/#\[sp\]/ /g;
	$triggercondition =~ s/\(DAYS\)/|/g;
    $triggercondition =~ s/~/&#126/g;
	$triggercondition =~ s/\\/&#92;/g;
	$triggercondition =~ s/'/&#39;/g;
	$triggercondition =~ s/"/&#34;/g;
	$triggercondition =~ s/\//&#47/g;
    $triggercondition =~ s/&#160/&#38;nbsp;/g;
	
    my $timeon = ReadingsVal( $Name, '.Trigger_time_1', '' );
    $timeon =~ s/#\[dp\]/:/g;
    $timeon =~ s/\[NEXTTIMER\]/&\#9252;/g;

    my $timeoff = ReadingsVal( $Name, '.Trigger_time_2', '' );
    $timeoff =~ s/#\[dp\]/:/g;
    $timeoff =~ s/\[NEXTTIMER\]/&\#9252;/g;

    my $timeononly = ReadingsVal( $Name, '.Trigger_time_3', '' );
    $timeononly =~ s/#\[dp\]/:/g;
    $timeononly =~ s/\[NEXTTIMER\]/&\#9252;/g;
    my $timeoffonly = ReadingsVal( $Name, '.Trigger_time_4', '' );
    $timeoffonly =~ s/#\[dp\]/:/g;
    $timeoffonly =~ s/\[NEXTTIMER\]/&\#9252;/g;
    my $timeonoffonly = ReadingsVal( $Name, '.Trigger_time_5', '' );
    $timeonoffonly =~ s/#\[dp\]/:/g;
    $timeonoffonly =~ s/\[NEXTTIMER\]/&\#9252;/g;

    my $ret = '';

########################
    my $blocking = '';
    $blocking = $hash->{helper}{savemodeblock}{blocking}
      if ( defined $hash->{helper}{savemodeblock}{blocking} );

    # endlosschleife
    if ( $blocking eq 'on' ) {
        $ret .= "<table border='$border' class='block wide' id=''>
		<tr class='even'>
		<td><center>&nbsp;<br>$LOOPTEXT";
        $ret .= "</td></tr></table><br>
		";
    }
######################
    # AT fehler
    my $errortest = "";
    $errortest = $hash->{helper}{error} if ( defined $hash->{helper}{error} );
    if ( $errortest ne "" ) {
        $ret .= "<table border='$border' class='block wide' id=''>
		 <tr class='even'>
		 <td><center>&nbsp;<br>$ATERROR<br>"
          . $errortest . "<br>&nbsp;
		 </td></tr></table><br>&nbsp;<br>
		 ";
    }

    # debugmode
    if ( $debugmode eq '2' || $debugmode eq '3' ) {
        my $Zeilen = "";
		my $pfad =  AttrVal( 'global', 'logdir', './log/' ) ;

		
		open( BACKUPDATEI,  $pfad."/MSwitch_debug_$Name.log" );
        while (<BACKUPDATEI>) {
            $Zeilen .= $_;
        }
        close(BACKUPDATEI);
        my $text = "";
        $text = $PROTOKOLL2 if AttrVal( $Name, 'MSwitch_Debug', "0" ) eq '2';
        $text = $PROTOKOLL3 if AttrVal( $Name, 'MSwitch_Debug', "0" ) eq '3';

        my $activelog = '';
        if ( defined $hash->{helper}{aktivelog}
            && $hash->{helper}{aktivelog} eq 'on' )
        {
            $activelog = 'checked';
        }

        if ( AttrVal( $Name, 'MSwitch_Modul_Mode', '0' ) ne '1' ) {
            $ret .= MSwitch_Modern_Debug_Log($debugmode, $text, $Zeilen, $CLEARLOG,
                $CLEARWINDOW, $activelog, $STOPLOG, $language);
        }
        else {
        $ret .= "<table border='$border' class='block wide' id=''>
			 <tr class='even'>
			 <td><center>&nbsp;<br>
			 $text<br>&nbsp;<br>";

        $ret .=
" <textarea name=\"log\" id=\"log\" rows=\"5\" cols=\"160\" STYLE=\"font-family:Arial;font-size:9pt;\">"
          . "$Zeilen"
          . "</textarea>";
        $ret .= "<br>&nbsp;<br>
			<input type=\"button\" id=\"\"
			value=\"$CLEARLOG\" onClick=\"clearlog();\"> 
			<input type=\"button\" id=\"\"
			value=\"$CLEARWINDOW\" onClick=\"clearlogwindow();\"> 
			<input id =\"autoscroll\" name=\"autoscroll\" type=\"checkbox\" checked> $ui_text->{autoscroll}
			<input id =\"activelog\" name=\"activelogging\" type=\"checkbox\" $activelog > $STOPLOG
			<br>&nbsp;<br>
			</td></tr></table><br>
			<br>
			";
        }
    }

    # einblendung wrong timespec
    if ( defined $hash->{helper}{wrongtimespec}
        and $hash->{helper}{wrongtimespec} ne "" )
    {
        $ret .= "
		<table border='$border' class='block wide' id=''>
		<tr class='even'>
		<td colspan ='3'><center><br>&nbsp;";
        $ret .= $hash->{helper}{wrongtimespec};
        $ret .= "<br>$WRONGSPEC1<br>";
        $ret .= "<br>&nbsp;</td></tr></table><br>";

    }
    if ( defined $hash->{helper}{wrongtimespeccond}
        and $hash->{helper}{wrongtimespeccond} ne "" )
    {
        $ret .= "
		<table border='$border' class='block wide' id=''>
		<tr class='even'>
		<td colspan ='3'><center><br>&nbsp;";
        $ret .= $hash->{helper}{wrongtimespeccond};
        $ret .= "<br>$WRONGSPEC2<br>";
        $ret .= "<br>&nbsp;</td></tr></table><br>
		 ";
    }

    if ( ReadingsVal( $Name, '.info', 'undef' ) ne "undef" ) {
        $info .= "
		<table border='$border' class='block wide' id=''>
		<tr class='even'>
		<td colspan ='3'><center><br>&nbsp;";
        $info .= ReadingsVal( $Name, '.info', '' );
        $info .= "<br>&nbsp;</td></tr></table><br>
		
		 ";
        $ret .= $info;
    }

    # anpassung durch configeinspielung
    if ( ReadingsVal( $Name, '.change', 'undef' ) ne "undef" ) {

        # geraeteliste
        my $dev;
        for my $name ( sort keys %defs ) {
            my $devicealias  = AttrVal( $name, 'alias',  "" );
            my $devicewebcmd = AttrVal( $name, 'webCmd', "noArg" );
            my $devicehash   = $defs{$name};
            my $deviceTYPE   = $devicehash->{TYPE};
            $dev .=
                "<option selected=\"\" value=\"$name\">"
              . $name . " (a: "
              . $devicealias
              . ")</option>";
        }

        my $sel = "<select  id = \"CID\" name=\"trigon\">" . $dev . "</select>";

        my @change = split( "\\|", ReadingsVal( $Name, '.change', 'undef' ) );
        my $out    = '';
        my $count  = 0;
        for my $changes (@change) {
            my @set = split( "#", $changes );
            $out .= $set[1];
            $out .=
                "<input type='' id='cdorg"
              . $count
              . "' name=''  value ='$set[0]' disabled> ersetzen durch:";

            if ( $set[2] eq "device" ) {
                my $newstring = $sel;
                my $newname   = "cdnew" . $count;
                $newstring =~ s/CID/$newname/g;
                $out .= $newstring;
            }
            else {
                $out .=
                    "&nbsp;<input type='' id='cdnew"
                  . $count
                  . "' name='' size='20'  value =''>";
            }
            $count++;
        }
#################################################
        $ret .= "
		<table border='0' class='block wide' id=''>
		<tr class='even'>
		<td>
		<center>
		<br>$HELPNEEDED<br>
		</td></tr>
		<tr class='even'>
		<td>";
        $ret .= ReadingsVal( $Name, '.change_info', '' );
        $ret .= "</td></tr>
		<tr class='even'>
		<td><center>"
          . $out . "</td></tr>
		<tr class='even'>
		<td><center>&nbsp;<br>
		<input type=\"button\" id=\"\"
		value=\"$ui_text->{save_changes}\" onClick=\"changedevices();\"> 
		<br>&nbsp;<br>
		</td></tr></table><br>
		 ";
###################################################
        $j1 = "<script type=\"text/javascript\">{";
        $j1 .=
"var t=\$(\"#MSwitchWebTR\"), ip=\$(t).attr(\"ip\"), ts=\$(t).attr(\"ts\");
	FW_replaceWidget(\"[name=aw_ts]\", \"aw_ts\", [\"time\"], \"12:00\");
	\$(\"[name=aw_ts] input[type=text]\").attr(\"id\", \"aw_ts\");";

        $j1 .= "function changedevices(){
    var count = $count;
	var string = '';
	for (i=0; i<count; i++)
		{
		var field1 = 'cdorg'+i;
		var field2 = 'cdnew'+i;
		string +=  document.getElementById(field1).value + '#' + document.getElementById(field2).value + '|';
		}
	var strneu = string.substr(0, string.length-1);
	strneu = strneu.replace(/ /g,'#[sp]');
	var  def = \"" . $Name . "\"+\" confchange \"+encodeURIComponent(strneu);
	location = location.pathname+\"?detail=" . $Name . "&cmd=set \"+addcsrf(def);
	}";
        $j1 .= "}</script>";
        return "$ret" . "$j1";
    }

###########################################
    if ( ReadingsVal( $Name, '.wrong_version', 'undef' ) ne "undef" ) {
        $ret .= "<table border='$border' class='block wide' id=''>
		 <tr class='even'>
		 <td><center>&nbsp;<br>$WRONGCONFIG"
          . ReadingsVal( $Name, '.wrong_version', '' )
          . "<br>$ui_text->{required_version} $vupdate<br>&nbsp;
		</td></tr></table><br>
		
		 ";
        fhem("deletereading $Name .wrong_version");

    }
#############################################

    if ( ReadingsVal( $Name, '.V_Check', $vupdate ) ne $vupdate ) {

        $ret .= "<table border='$border' class='block wide' id=''>
		 <tr class='even'>
		 <td><center>&nbsp;<br>$VERSIONCONFLICT<br>&nbsp;<br>
		<input type=\"button\" id=\"\"
		value=\"$ui_text->{try_update} $vupdate\" onClick=\"vupdate();\"> 
		<br>&nbsp;<br>
		</td></tr></table><br>
		<br>
		 ";
        $j1 = "<script type=\"text/javascript\">{";
        $j1 .=
"var t=\$(\"#MSwitchWebTR\"), ip=\$(t).attr(\"ip\"), ts=\$(t).attr(\"ts\");
	FW_replaceWidget(\"[name=aw_ts]\", \"aw_ts\", [\"time\"], \"12:00\");
	\$(\"[name=aw_ts] input[type=text]\").attr(\"id\", \"aw_ts\");";
        $j1 .= "function vupdate(){
    conf='';
	var  def = \"" . $Name . "\"+\" VUpdate \"+encodeURIComponent(conf);
	//alert(def);
	location = location.pathname+\"?detail=" . $Name . "&cmd=set \"+addcsrf(def);
	}";
        $j1 .= "}</script>";
        return "$ret" . "$j1";
    }

#########################################

    if ( !IsDisabled($Name) && ReadingsVal( $Name, 'state', 'undef' ) eq "inactive" ) {
        $ret .= "<table border='$border' class='block wide' id=''>
		 <tr class='even'>
		 <td><center>&nbsp;<br>$INACTIVE<br>&nbsp;<br>
		 </td></tr></table><br>";
    }
####################

    $ret .= '<!--MSW_MODERN_SPLIT:trigger-->';
    # trigger start
    my $triggerhtml = "
<!--start Ausloesendes Geraet -->
<!-- folgende HTML-Kommentare duerfen nicht geloescht werden -->
<!-- 
info: festlegung einer zelleknoehe
MS-cellhigh=30;
-->
<!--
MS-HIDEDUMMY
MS-TRIGGER
MS-WHITELIST
MS-ONAND1
MS-ONAND2
MS-EXEC1
MS-EXEC2
MS-EXECALL
MS-CONDITION
MS-HELPtime
MS-HELPdevice
MS-HELPtime
MS-HELPdevice
MS-HELPwhitelist
MS-HELPexecdmd
MS-HELPcond
MS-Alert
--> 
<table MS-HIDEDUMMY border='0' cellpadding='4' informid='hidedummy' class='block wide' style='border-spacing:0px;'>
	<tr class='even'>
		<td colspan='4'>trigger device/time</td>
	</tr>
	<tr class='even'>
		<td>MS-HELPdevice</td>
		<td>trigger device </td>
		<td colspan='2' >MS-TRIGGER</td>
	</tr>
	<tr class='even'>
		<td></td>
		<td></td>
		<td colspan = '2'>MS-Alert</td>
	</tr>
		<tr class='even'>
		<td></td>
		<td></td>
		
		<td colspan='2'>
		&nbsp;<br>search devices: <input id='searchstringtrigger' name='info' type='text' value='' onkeyup=\"searchtriggerdevice()\">&nbsp;
		&nbsp;
		</td>
	</tr>
	<tr class='even'>
		<td colspan='4'>&nbsp;</td>
	</tr>
	<tr MS-HIDEWHITELIST class='even'>
		<td>MS-HELPwhitelist</td>
		<td>Trigger Device Global Whitelist</td>
		<td>&nbsp;</td>
		<td>MS-WHITELIST</td>
	</tr>
	<tr MS-HIDEFULL class='even'>
		<td>MS-HELPtime</td>
		<td></td>
		<td>switch MSwitch on and execute CMD1 at</td>
		<td>MS-ONAND1</td>
	</tr>
	<tr MS-HIDEFULL class='even'>
		<td>MS-HELPexecdmd</td>
		<td>&nbsp;</td>
		<td>switch MSwitch off and execute CMD2 at</td>
		<td>MS-ONAND2</td>
	</tr>
	<tr class='even'>
		<td>&nbsp;</td>
		<td>trigger time</td>
		<td>execute CMD1 only</td>
		<td>MS-EXEC1</td>
	</tr>
	<tr class='even'>
		<td>&nbsp;</td>
		<td>&nbsp;</td>
		<td>execute CMD2 only</td>
		<td>MS-EXEC2</td>
	</tr>
	<tr class='even'>
		<td>&nbsp;</td>
		<td>&nbsp;</td>
		<td>execute CMD1 and CMD2 only</td>
		<td>MS-EXECALL</td>
	</tr>
	<tr class='even'>
		<td>MS-HELPcond</td>
		<td>MS-CONDTEXT</td>
		<td>&nbsp;</td>
		<td>MS-CONDITION MS-CHECKCONDITION</td>
	</tr>

	<tr class='even'>
		<td colspan ='4'>MS-modify</td>
	</tr>
</table><br>
<!--end Ausloesendes Geraet -->
";

    # Nur die Standardvorlage modernisieren. Ein eigenes Develop_Trigger bleibt vorrangig.
    if ( AttrVal( $Name, 'MSwitch_Modul_Mode', '0' ) ne '1' ) {
        $triggerhtml = MSwitch_Modern_Trigger_Template($triggerhtml, $language);
    }
    $triggerhtml = AttrVal( $Name, 'MSwitch_Develop_Trigger', $triggerhtml );

    @translate = MSwitch_UI_TranslationRows('trigger', $language, $Name, $triggerhtml);

    my $MSHELPexeccmd    = "";
    my $MSHEPLtrigger    = "";
    my $MSHEPLwhitelist  = "";
    my $MSHEPtime        = "";
    my $MSHELPcond       = "";
    my $MStrigger        = "";
    my $MSwhitelist      = "";
    my $MSmodify         = "";
    my $MScondition      = "";
    my $MSonand1         = "";
    my $MSonand2         = "";
    my $MSexec1          = "";
    my $MSexec2          = "";
    my $MSexec12         = "";
    my $MSconditiontext  = "";
    my $MShidefull       = "";
    my $MSHidedummy      = "";
    my $MSHidewhitelist  = "id='triggerwhitelist'";
    my $MScheckcondition = "";

    my $inhalt5     = "switch $Name on and execute cmd1";
    my $displaynot  = '';
    my $displayntog = '';
    my $help        = "";
    my $visible     = 'visible';

    if ( $devicemode eq "Notify" ) {
        $MShidefull = "style='display:none;'";
        $displaynot = "style='display:none;'";

    }

    if ( $devicemode eq "Toggle" ) {
        $displayntog = "style='display:none;'";
        $inhalt5     = "toggle $Name and execute cmd1/cmd2";
    }

    if ( $devicemode ne "Dummy" ) {
        $MSHidedummy = "";
    }
    else {
        $MSHidedummy = "style ='visibility: collapse'";
        $MShidefull  = "style='display:none;'";
        $displaynot  = "style='display:none;'";
    }

    $MStrigger =
"<br><select style=\"width:700px;\" size='1' id =\"trigdevnew\" name=\"trigdevnew\">"
      . "</select>";

    if ( $globalon ne 'on' ) {
        $MSHidewhitelist =
          "id='triggerwhitelist' style ='visibility: collapse'";
    }

    $MSwhitelist =
"<input type='text' id ='triggerwhite' name='triggerwhitelist' size='35' value ='"
      . ReadingsVal( $Name, '.Trigger_Whitelist', '' )
      . "' onClick=\"javascript:bigwindow(this.id,'',2);\" >";

    $MSonand1 =
        "<input type='text' id='timeon' name='timeon' size='35'  value ='"
      . $timeon
      . "' onClick=\"javascript:bigwindow(this.id,'web',3);\">";
    $MSonand2 =
        "<input type='text' id='timeoff' name='timeoff' size='35'  value ='"
      . $timeoff
      . "' onClick=\"javascript:bigwindow(this.id,'web',3);\">";
    $MSexec1 =
      "<input type='text' id='timeononly' name='timeononly' size='35'  value ='"
      . $timeononly
      . "' onClick=\"javascript:bigwindow(this.id,'web',3);\">";

    if ( $hash->{MSwitch_Init} ne 'define' ) {
        $MSexec2 =
"<input type='text' id='timeoffonly' name='timeoffonly' size='35'  value ='"
          . $timeoffonly
          . "'onClick=\"javascript:bigwindow(this.id,'web',3);\">";

        $MSexec12 =
"<input type='text' id='timeonoffonly' name='timeonoffonly' size='35'  value ='"
          . $timeonoffonly
          . "' onClick=\"javascript:bigwindow(this.id,'web',3);\">";
    }

    $MSconditiontext = "Trigger condition (events only)";

    if ( AttrVal( $Name, 'MSwitch_Condition_Time', "0" ) eq '1' ) {
        $MSconditiontext = "Trigger condition (time&events)";
    }

    if ( $debugmode eq '1' || $debugmode eq '3' ) {
        $MScheckcondition =
" <input name='info' type='button' value='check condition' onclick=\"javascript: checkcondition('triggercondition','$Name:trigger:conditiontest')\">";
    }

    $MScondition =
"<input type='text' id='triggercondition' name='triggercondition' size='35' value ='"
      . $triggercondition
      . "' onClick=\"javascript:bigwindow(this.id,'',1);\" >";

    if ( AttrVal( $Name, 'MSwitch_Help', "0" ) eq '1' ) {
        $MSHEPLtrigger =
"<input name='info' type='button' value='&#9432;' class='msw-context-help' onclick=\"hilfe('trigger')\">";
        $MSHEPLwhitelist =
"<input name='info' type='button' value='&#9432;' class='msw-context-help' onclick=\"hilfe('whitelist')\">";
        $MSHEPLtrigger =
"<input name='info' type='button' value='&#9432;' class='msw-context-help' onclick=\"hilfe('trigger')\">";
        $help =
"<input name='info' type='button' value='&#9432;' class='msw-context-help' onclick=\"hilfe('execcmd')\">&nbsp;";
        $MSHELPcond =
"<input name='info' type='button' value='&#9432;' class='msw-context-help' onclick=\"hilfe('triggercondition')\">";
    }

    $MSmodify =
"<input type=\"button\" id=\"aw_trig\" value=\"modify Trigger Device\"$disable>";

    $triggerhtml =~ s/MS-HELPexecdmd/$MSHELPexeccmd/g;
    $triggerhtml =~ s/MS-HELPdevice/$MSHEPLtrigger/g;
    $triggerhtml =~ s/MS-HELPwhitelist/$MSHEPLwhitelist/g;
    $triggerhtml =~ s/MS-HELPtime/$MSHEPLtrigger/g;
    $triggerhtml =~ s/MS-HELPcond/$MSHELPcond/g;
    $triggerhtml =~ s/MS-modify/$MSmodify/g;
    $triggerhtml =~ s/MS-TRIGGER/$MStrigger/g;
    $triggerhtml =~ s/MS-WHITELIST/$MSwhitelist/g;
    $triggerhtml =~ s/MS-CONDITION/$MScondition/g;
    $triggerhtml =~ s/MS-ONAND1/$MSonand1/g;
    $triggerhtml =~ s/MS-ONAND2/$MSonand2/g;
    $triggerhtml =~ s/MS-EXEC1/$MSexec1/g;
    $triggerhtml =~ s/MS-EXEC2/$MSexec2/g;
    $triggerhtml =~ s/MS-EXECALL/$MSexec12/g;
    $triggerhtml =~ s/MS-CONDTEXT/$MSconditiontext/g;
    $triggerhtml =~ s/MS-HIDEFULL/$MShidefull/g;
    $triggerhtml =~ s/MS-HIDEDUMMY/$MSHidedummy/g;
    $triggerhtml =~ s/MS-HIDEWHITELIST/$MSHidewhitelist/g;
    $triggerhtml =~ s/MS-CHECKCONDITION/$MScheckcondition/g;
    $triggerhtml =~ s/MS-Alert/$alert1/g;

    # MSW_UI_EXTERNAL_LANGUAGES: neue Sprachen nur sichtbare Beschriftungen uebersetzen.
    if ($language ne 'DE' && $language ne 'EN') {
        $triggerhtml = MSwitch_UI_TranslateHTML($triggerhtml, \@translate);
    } else {
        for (@translate) {
            my ( $wert1, $wert2 ) = split( /->/, $_ );
            $triggerhtml =~ s/$wert1/$wert2/g;
        }
    }

    $ret .=
"<div id='MSwitchWebTR' nm='$hash->{NAME}' cellpadding='0' style='border-spacing:0px;'>"
      . $triggerhtml
      . "</div>";
    $ret .= '<!--MSW_MODERN_SPLIT:event-->';
################### eventsteuerung

    my $MSTRIGGER;
    my $MSCMDONTRIGGER  = "";
    my $MSCMDOFFTRIGGER = "";
    my $MSCMD1TRIGGER   = "";
    my $MSCMD2TRIGGER   = "";
    my $MSSAVEEVENT     = "";
    my $MSADDEVENT      = "";
    my $MSMODLINE       = "";
    my $MSTESTEVENT     = "";
    my $MSHELP5         = "";
    my $MSHELP6         = "";
    my $MSHELP7         = "";
    my $MSHELP8         = "";
    my $MSHELP9         = "";
    my $MSHELP10        = "";
    my $MSHELP11        = "";
    my $eventhtml       = "
<!-- folgende HTML-Kommentare duerfen nicht geloescht werden -->
<!-- 
info: festlegung einer zellenhoehe
MS-cellhigh=30;
-->
<!-- start htmlcode -->
<!-- start Event Details-->
<table border='0' cellpadding='2' class='block wide' style='border-spacing:0px;'>
		<tr>
		<td colspan='4'>event details:</td>
	</tr>

	<tr>
		<td colspan='4'>&nbsp;</td>
	</tr>
	<tr>
		<td>MS-HELP5</td>
		<td>Save incomming events permanently</td>
		<td>MS-SAVEEVENT</td>
		<td>&nbsp;</td>
	</tr>
		<tr>
		<td>MS-HELP7</td>
		<td>event monitor</td>
		<td><input id =\"eventmonitor\" name=\"eventmonitor\" type=\"checkbox\"></td>
		<td>&nbsp;</td>
	</tr>
	<tr>
		<td>MS-HELP6</td>
		<td>Add event manually</td>
		<td nowrap>MS-ADDEVENT</td>
		<td>&nbsp;</td>
	</tr>
	
	<tr>
		<td id='log' colspan='1'></td>
		<td id='log1' colspan='1'></td>
		<td id='log2' colspan='1'></td>
		<td id='log3' colspan='1'></td>
	</tr>
	<tr>
		<td colspan='4'>MS-TESTEVENT MS-MODLINE</td>	
	</tr>
</table>
<br>
<!-- end Event Details-->
";

    if ( AttrVal( $Name, 'MSwitch_Modul_Mode', '0' ) ne '1' ) {
        $eventhtml = MSwitch_Modern_Event_Template($eventhtml);
    }
    @translate = MSwitch_UI_TranslationRows('events', $language, $Name, $eventhtml);

    my $selectedcheck3 = "";
    my $SELF           = $Name;
    my $testlog        = ReadingsVal( $Name, '.Trigger_log', 'on' );
    if ( $testlog eq 'on' ) {
        $selectedcheck3 = "checked=\"checked\"";
    }

    $MSSAVEEVENT ="<input id ='eventsave'  $selectedcheck3 name=\"aw_save\" type=\"checkbox\" $disable>";
    if ( AttrVal( $Name, 'MSwitch_Help', "0" ) eq '1' ) {
        $MSHELP5 =
"<input name='info' type='button' value='&#9432;' class='msw-context-help' onclick=\"hilfe('saveevent')\">&nbsp;";
        $MSHELP6 =
"<input name='info' type='button' value='&#9432;' class='msw-context-help' onclick=\"hilfe('addevent')\">&nbsp;";
        $MSHELP7 =
"<input name='info' type='button' value='&#9432;' class='msw-context-help' onclick=\"hilfe('eventmonitor')\">&nbsp;";
    }

    $MSADDEVENT =
      "<input type='text' id='add_event' name='add_event' size='40'  value =''>
		<input type=\"button\" id=\"aw_addevent\" value=\"add event\"$disable>";

    $MSMODLINE =
"<input type=\"button\" id=\"aw_md20\" value=\"clear saved events\" $disable>";

    if (
        (
               AttrVal( $Name, 'MSwitch_Debug', "0" ) eq '1'
            || AttrVal( $Name, 'MSwitch_Debug', "0" ) eq '3'
        )
        && $optiongeneral ne ''
      )
    {
        $MSTESTEVENT =
            "<select id = \"eventtest\" name=\"eventtest\">"
          . $optiongeneral
          . "</select><input type=\"button\" id=\"aw_md2\" value=\"test event\"$disable onclick=\"javascript: checkevent(document.querySelector('#eventtest').value)\">";
    }

    $eventhtml =~ s/MS-SAVEEVENT/$MSSAVEEVENT/g;
    $eventhtml =~ s/MS-ADDEVENT/$MSADDEVENT/g;
    $eventhtml =~ s/MS-MODLINE/$MSMODLINE/g;
    $eventhtml =~ s/MS-TESTEVENT/$MSTESTEVENT/g;
    $eventhtml =~ s/MS-HELP5/$MSHELP5/g;
    $eventhtml =~ s/MS-HELP6/$MSHELP6/g;
    $eventhtml =~ s/MS-HELP7/$MSHELP7/g;

    # MSW_UI_EXTERNAL_LANGUAGES: neue Sprachen nur sichtbare Beschriftungen uebersetzen.
    if ($language ne 'DE' && $language ne 'EN') {
        $eventhtml = MSwitch_UI_TranslateHTML($eventhtml, \@translate);
    } else {
        for (@translate) {
            my ( $wert1, $wert2 ) = split( /->/, $_ );
            $eventhtml =~ s/$wert1/$wert2/g;
        }
    }

    if (   $triggerdevice ne 'no_trigger'
        || $selftrigger > 0
        || ( $selftrigger > 0 && $devicemode eq "Dummy" ) )
    {
        $ret .=
"<div id='MSwitchWebTR' nm='$hash->{NAME}' cellpadding='0' style='border-spacing:0px;'>"
          . $eventhtml
          . "</div>";

    }
###########################################################
###########################################################
    $ret .= '<!--MSW_MODERN_SPLIT:distributor-->';
    # id event bridge neu
###########################################################
###########################################################
    my $distributline = 0;

    my $dist = '';

    if (
        $expertmode eq "1"
        && (   $triggerdevice ne 'no_trigger'
            || $selftrigger > 0
            || ( $selftrigger > 0 && $devicemode eq "Dummy" ) )
      )
    {

        my ($MSDELETE,$MSADDDISTRI,$MSSAVEDISTRI) = @$ui_text{qw(MSDELETE MSADDDISTRI MSSAVEDISTRI)};
        my $execute_id = MSwitch_Modern_Escape($ui_text->{execute_id});
        # Beschriftungen fuer das mobile Raster separat adressierbar.
        my $dist_gap = "<span class='msw-dist-gap'>&nbsp;</span>";
        my $dist_header_label = "<span class='msw-dist-header-label'>$MSDISTRIBUTORTEXT</span>";
        my $dist_event_label = "<span class='msw-dist-event-label'>$MSDISTRIBUTOREVENT</span>";
        my $dist_event_label_raw = "<span class='msw-dist-event-label'>$MSDISTRIBUTOREVENT:</span>";
        my $dist_id_label = "<span class='msw-dist-id-label'>$execute_id</span>";
        my $dist_cmd_label = "<span class='msw-dist-cmd-label'>CMD</span>";

        $dist = "<div id='Distributor'>
			<table border='0'  class='block wide' nm='$hash->{NAME}'>
			<tr class=\"even\"><td colspan='2'nowrap>";

        if ( AttrVal( $Name, 'MSwitch_Help', "0" ) eq '1' ) {
            $dist .=
"<input name='info' type='button' value='&#9432;' class='msw-context-help' onclick=\"hilfe('eventdistributor')\">$dist_gap";
        }

        $dist .= "$dist_header_label$dist_gap
			<input id ='aw_dist1' name='' type='button' value='$MSADDDISTRI' onclick='adddistributor()'>
			</td></tr>
			<tr class=\"even\"><td>&nbsp;</td><td></td></tr>";

        # ID-Farben: dieselbe zentrale Zuordnung wie bei den Befehlszweigen.
        # Der Wechsel aktualisiert nur die Optik und ruft danach wie bisher die Pruefung auf.
        my $dist_idwechsel = q{var farbe = this.options[this.selectedIndex] ? this.options[this.selectedIndex].getAttribute('data-mswitch-id-color') : 'inherit'; this.style.setProperty('color',farbe,'important'); this.style.setProperty('border-left-color',farbe,'important'); checkdistricode()};
        my $dist_startfarbe = MSwitch_ID_Farbe($anzahl >= 1 ? 1 : 0);

        my $toid = $hash->{helper}{eventtoid};
        for my $a ( keys %$toid ) {

            my $sel1 = "";
            my $sel2 = "";
            my @toid = split( / /, $hash->{helper}{eventtoid}{$a} );
            if ( $toid[0] eq "cmd1" ) { $sel1 = "selected"; }
            if ( $toid[0] eq "cmd2" ) { $sel2 = "selected"; }

            my $finaloptionid = '';
            my $dist_idfarbe = $dist_startfarbe;
            for ( my $i = 1 ; $i < $anzahl + 1 ; $i++ ) {

                my $idsel = "";
                my $farbe = MSwitch_ID_Farbe($i);
                if ( $toid[2] eq $i ) {
                    $idsel = "selected";
                    $dist_idfarbe = $farbe;
                }
                $finaloptionid .=
                  "<option $idsel value='$i' data-mswitch-id-color='$farbe'>$i</option>";
            }

            $dist .= "<tr class=\"even\">
				<td id='line1-" . $distributline . "'nowrap>
				$dist_event_label
				<select id = 'ideventNR"
              . $distributline . "' name='' onchange='checkdistricode()'>
				<option selected='selected' value='$a'>$a</option>
				$optiongeneral
				</select>
				</td>";

            $dist .= "<td id='line2-" . $distributline . "' width='100%'>";

            $dist .= "$dist_id_label
				<select id = 'ideventID"
              . $distributline . "' name='' style='color:$dist_idfarbe !important; border-left:4px solid $dist_idfarbe !important; font-weight:bold;' onchange=\"$dist_idwechsel\">
				 $finaloptionid
				</select>
				$dist_gap";

            $dist .= "$dist_cmd_label
				<select id = 'ideventCMD"
              . $distributline . "' name='' onchange='checkdistricode()'>
				<option $sel1 value='1'>1</option>
				<option $sel2 value='2'>2</option>
				</select>
				$dist_gap
				<input id ='aw_dist_del$distributline' name='' type='button' value='$MSDELETE' onclick='deletedistributor("
              . $distributline . ")'>";

            $dist .= "</td></tr>";

            $distributline++;
        }

        $dist .= "<!--newline-->";

        $dist .= "
				<tr class=\"even\"><td colspan='2'>
				$dist_gap
				</td></tr>
			<tr class=\"even\"><td colspan='2'>
			<input id ='aw_dist' name='' type='button' value='$MSSAVEDISTRI' onclick='savedistributor()'>
			</td>
			</tr>
			</table>
			</div>";

        my $finaloptionid = '';
        for ( my $i = 1 ; $i < $anzahl + 1 ; $i++ ) {

            my $farbe = MSwitch_ID_Farbe($i);
            $finaloptionid .= "<option value='$i' data-mswitch-id-color='$farbe'>$i</option>";
        }

        $dist .= "<table style='display:none;' id ='rawcode'>
			<tr class=\"even\">
			<td id='line1-' nowrap>
				$dist_event_label_raw
				<select id = 'ideventNR' name='' onchange='checkdistricode()'>
				<option selected='selected' value='undefined'>no_trigger</option>
				$optiongeneral
				</select>
				</td>
				<td id='line2-' width='100%'>
				$dist_id_label
				<select id = 'ideventID' name='' style='color:$dist_startfarbe !important; border-left:4px solid $dist_startfarbe !important; font-weight:bold;' onchange=\"$dist_idwechsel\">
				 $finaloptionid
				</select>
				$dist_gap
				$dist_cmd_label
				<select id = 'ideventCMD' name='' onchange='checkdistricode()'>
				<option value='1'>1</option>
				<option value='2'>2</option>
				</select>
				$dist_gap
				<input id ='aw_dist2' name='' type='button' value='$MSDELETE' onclick='deletedistributor(LINENUMBER)'>
				</td></tr>
			</table>
			<br>
			";
    }

    $ret .= $dist;

    $ret .= '<!--MSW_MODERN_SPLIT:triggerdetail-->';

    #  $optiongeneral
###################################################################
    # trigger ende
####################

    my $triggerdetailhtml = "
<!-- folgende HTML-Kommentare duerfen nicht geloescht werden -->
<!-- 
info: festlegung einer zelleknoehe
MS-cellhigh=30;
-->
<!-- start htmlcode -->
<!-- start Trigger Details-->
<table border='0' cellpadding='2' class='block wide' style='border-spacing:0px;'>
		<tr>
		<td colspan='4'>trigger details:</td>
	</tr>
	<tr MS-HIDE>
		<td>MS-HELP9</td>
		<td>MS-CHANGETEXT</td>
		<td>MS-TRIGGER</td>
		<td>MS-ONCMD1TRIGGER</td>
	</tr>
	<tr MS-HIDE MS-HIDE1>
		<td>MS-HELP8</td>
		<td>switch $Name off and execute cmd2</td>
		<td>MS-TRIGGER</td>
		<td>MS-OFFCMD2TRIGGER</td>
	</tr>
	<tr>
		<td>&nbsp;</td>
		<td>&nbsp;</td>
		<td>&nbsp;</td>
		<td>&nbsp;</td>
	</tr>
	<tr MS-HIDE1>
		<td>MS-HELP10</td>
		<td>execute only cmd1</td>
		<td>MS-TRIGGER</td>
		<td>MS-CMD1TRIGGER</td>
	</tr>
	<tr MS-HIDE1>
		<td>MS-HELP11</td>
		<td>execute only cmd2</td>
		<td>MS-TRIGGER</td>
		<td nowrap>MS-CMD2TRIGGER</td>
	</tr>
	<tr>
		<td colspan='4'>MS-MODLINE</td>
		
	</tr>
</table>
<br>
<!-- end Trigger Details-->

";

#####################

    if ( AttrVal( $Name, 'MSwitch_Modul_Mode', '0' ) ne '1' ) {
        $triggerdetailhtml = MSwitch_Modern_Triggerdetails_Template($triggerdetailhtml, $Name);
    }
    my $extrakt2 = $triggerdetailhtml;
    $extrakt2 =~ s/\n/#/g;

    $extrakthtml = $extrakt2;

    # umstellen auf globales attribut !!!!!!
    @translate = MSwitch_UI_TranslationRows('triggerdetails', $language, $Name, $triggerdetailhtml);

    $extrakthtml =~ m/<!-- start htmlcode -->(.*)/;
    $triggerdetailhtml = $1;
    $triggerdetailhtml =~ s/#/\n/g;

    #my $selftrigger       = "";
    my $showtriggerdevice = $Triggerdevice;
    my $triggerdetails_unavailable = 0;
    if (   AttrVal( $Name, "MSwitch_Selftrigger_always", 0 ) > 0
        && ReadingsVal( $Name, '.Trigger_device', 'no_trigger' ) ne
        'no_trigger' )
    {
        $selftrigger       = 1;
        $showtriggerdevice .= " (" . $ui_text->{trigger_or_self} . ")";
    }
    elsif (AttrVal( $Name, "MSwitch_Selftrigger_always", 0 ) > 0
        && ReadingsVal( $Name, '.Trigger_device', 'no_trigger' ) eq
        'no_trigger' )
    {
        $selftrigger       = 1;
        $showtriggerdevice = "MSwitch_Self:";
    }

    if (   ( $triggerdevice ne 'no_trigger' )
        || ( $devicemode eq 'Dummy' && $selftrigger > 0 ) )
    {
        $MSTRIGGER = $ui_text->{trigger_source} . " " . $showtriggerdevice . "";
        $MSCMDONTRIGGER =
          "<select id = \"trigon\" name=\"trigon\">" . $optionon . "</select>";
##############
        my $fieldon = "";
        if ( $triggeron =~ m/{(.*)}/ ) {
            my $exec = "\$fieldon = " . $1;
            {
                no warnings;
                eval($exec);
            }
            $MSCMDONTRIGGER .=
"<input style='background-color:#e5e5e5;' name='info' readonly value='value = "
              . $fieldon . "'>";
        }
        #####################

        $MSCMDOFFTRIGGER =
            "<select id = \"trigoff\" name=\"trigoff\">"
          . $optionoff
          . "</select>";

        ##############
        my $fieldoff = "";
        if ( $triggeroff =~ m/{(.*)}/ ) {
            my $exec = "\$fieldoff = " . $1;
            {
                no warnings;
                eval($exec);
            }
            $MSCMDOFFTRIGGER .=
"<input style='background-color:#e5e5e5;' name='info' readonly value='value = "
              . $fieldoff . "'>";
        }
        #####################

        $MSCMD1TRIGGER =
            "<select id = \"trigcmdon\" name=\"trigcmdon\">"
          . $optioncmdon
          . "</select>";

        ##############
        my $fieldcmdon = "";
        if ( $triggercmdon =~ m/{(.*)}/ ) {
            my $exec = "\$fieldcmdon = " . $1;
            {
                no warnings;
                eval($exec);
            }
            $MSCMD1TRIGGER .=
"<input style='background-color:#e5e5e5;' name='info' readonly value='value = "
              . $fieldcmdon . "'>";
        }

        if ( $hash->{MSwitch_Init} ne 'define' ) {
            $MSCMD2TRIGGER =
                "<select id = \"trigcmdoff\" name=\"trigcmdoff\">"
              . $optioncmdoff
              . "</select>";

            ##############
            my $fieldcmdoff = "";
            if ( $triggercmdoff =~ m/{(.*)}/ ) {
                my $exec = "\$fieldcmdoff = " . $1;
                {
                    no warnings;
                    eval($exec);
                }
                $MSCMD2TRIGGER .=
"<input style='background-color:#e5e5e5;' name='info' readonly value='value = "
                  . $fieldcmdoff . "'>";
            }
            #####################
        }

        $MSSAVEEVENT =
          "<input $selectedcheck3 name=\"aw_save\" type=\"checkbox\" $disable>";

        if ( AttrVal( $Name, 'MSwitch_Help', "0" ) eq '1' ) {
            $MSHELP8 =
"<input name='info' type='button' value='&#9432;' class='msw-context-help' onclick=\"hilfe('cmd2off')\">&nbsp;";
            $MSHELP9 =
"<input name='info' type='button' value='&#9432;' class='msw-context-help' onclick=\"hilfe('cmd2on')\">&nbsp;";

            $MSHELP10 =
"<input name='info' type='button' value='&#9432;' class='msw-context-help' onclick=\"hilfe('cmd2ononly')\">&nbsp;";
            $MSHELP11 =
"<input name='info' type='button' value='&#9432;' class='msw-context-help' onclick=\"hilfe('cmd2offonly')\">&nbsp;";

        }

        $MSMODLINE =
"<input type=\"button\" id=\"aw_md\" value=\"modify Trigger\" $disable>";

    }
    else {
        $triggerdetails_unavailable = 1;
        $triggerdetailhtml =
"<div style='display:none;border-spacing:0px;'><p id=\"MSwitchWebTRDT\">no show</p></div>";
    }

##############################################################

    #MS-HIDEWHITELIST
    $triggerdetailhtml =~ s/MS-OFFCMD2TRIGGER/$MSCMDOFFTRIGGER/g;
    $triggerdetailhtml =~ s/MS-ONCMD1TRIGGER/$MSCMDONTRIGGER/g;
    $triggerdetailhtml =~ s/MS-CMD2TRIGGER/$MSCMD2TRIGGER/g;
    $triggerdetailhtml =~ s/MS-CMD1TRIGGER/$MSCMD1TRIGGER/g;
    $triggerdetailhtml =~ s/MS-TRIGGER/$MSTRIGGER/g;
    $triggerdetailhtml =~ s/MS-MODLINE/$MSMODLINE/g;
    $triggerdetailhtml =~ s/MS-CHANGETEXT/$inhalt5/g;
    $triggerdetailhtml =~ s/MS-HIDE1/$displayntog/g;
    $triggerdetailhtml =~ s/MS-HIDE/$displaynot/g;
    $triggerdetailhtml =~ s/MS-HELP5/$MSHELP5/g;
    $triggerdetailhtml =~ s/MS-HELP6/$MSHELP6/g;
    $triggerdetailhtml =~ s/MS-HELP7/$MSHELP7/g;
    $triggerdetailhtml =~ s/MS-HELP8/$MSHELP8/g;
    $triggerdetailhtml =~ s/MS-HELP9/$MSHELP9/g;
    $triggerdetailhtml =~ s/MS-HELP10/$MSHELP10/g;
    $triggerdetailhtml =~ s/MS-HELP11/$MSHELP11/g;

    # MSW_UI_EXTERNAL_LANGUAGES: neue Sprachen nur sichtbare Beschriftungen uebersetzen.
    if ($language ne 'DE' && $language ne 'EN') {
        $triggerdetailhtml = MSwitch_UI_TranslateHTML($triggerdetailhtml, \@translate);
    } else {
        for (@translate) {
            my ( $wert1, $wert2 ) = split( /->/, $_ );
            $triggerdetailhtml =~ s/$wert1/$wert2/g;
        }
    }

    # Dieselbe Bedingung wie die Original-Triggerdetails; keine Triggerlogik aendern.
    if ($triggerdetails_unavailable
        && AttrVal($Name, 'MSwitch_Modul_Mode', '0') ne '1') {
        my $key = $devicemode eq 'Dummy' ? 'triggerdetails_unavailable_dummy' : 'triggerdetails_unavailable';
        my $hint = $ui_text->{$key};
        if (!defined($hint) || $hint eq '' || $hint eq "[$key]") {
            if ($devicemode eq 'Dummy') {
                $hint = $language eq 'DE' ? 'Im Dummy-Modus sind Triggerdetails erst bei aktiviertem Selbsttrigger verfuegbar.'
                    : 'In Dummy mode, trigger details are available once the self-trigger is enabled.';
            } else {
                $hint = $language eq 'DE' ? 'Bitte zuerst unter Geraet und Zeitsteuerung ein Ausloesegeraet auswaehlen und speichern. Danach sind die Triggerdetails verfuegbar.'
                    : 'First select and save a trigger device under Device and time control. Trigger details will then be available.';
            }
        }
        $hint = MSwitch_Modern_Escape($hint);
        $triggerdetailhtml .= "<div class='msw-modern-empty-note' role='note'>$hint</div>";
    }
    $ret .=
"<div id='MSwitchWebTRDT' nm='$hash->{NAME}' cellpadding='0' style='border-spacing:0px;'>"
      . $triggerdetailhtml
      . "</div>";

    $ret .= '<!--MSW_MODERN_SPLIT:devices-->';
    #auswfirst  MSwitch_Selftrigger_always
    my $style = "";
    if (   AttrVal( $Name, 'MSwitch_Mode', 'Notify' ) eq "Dummy"
        && AttrVal( $Name, 'MSwitch_Selftrigger_always', 0 ) == 0 )
    {
        $style = " style ='visibility: collapse' ";
    }

    my $MSSAVED        = "";
    my $MSSELECT       = "";
    my $MSSECONDSELECT = "";
    my $MSTHIRDSELECT  = "";
    my $MSHELP         = "";
    my $MSEDIT         = "";
    my $MSMOD          = "";
    my $MSMODNEW       = "";

    # <td>MS-SECONDSELECT</td>
    my $selectaffectedhtml = "
<!--start zu schaltende Geraete -->
<!-- folgende HTML-Kommentare duerfen nicht geloescht werden -->
";

    $selectaffectedhtml .= "
<table width='100%' border='$border' class='block wide' $style >
	<tr>
		<td nowrap colspan='5'>affected devices<br>MS-SAVED</td>
	</tr>
	<tr>
		<td>&nbsp;</td>
		<td nowrap><center>available devices</td>
		<td>&nbsp;</td>
		<td nowrap><center>selected devices</td>
		<td width='100%'>&nbsp;</td>
	</tr>
	<tr>
		<td nowrap>MS-HELP</td>
		<td>MS-SECONDSELECT</td>
		<td nowrap>
		&nbsp;&nbsp;&nbsp;
		<input name='info' type='button' value='>>' onclick=\"selectdevices('') \">
		<input name='info' type='button' value='<<' onclick=\"deletedevices('') \">
		&nbsp;&nbsp;&nbsp;</td>
		<td>MS-THIRDSELECT</td>
		<td>&nbsp;</td>
	</tr>
	<tr>
		<td>&nbsp;</td>
		<td>&nbsp;</td>
		<td>&nbsp;</td>
		<td>&nbsp;</td>
		<td width='100%'>&nbsp;</td>
	</tr>
	<tr>
		<td>&nbsp;</td>
		<td nowrap colspan='4'>
		&nbsp;search devices: <input id='searchstring' name='info' type='text' value='' onkeyup=\"searchdevice()\">&nbsp;
		&nbsp;filter (TYPE):
		<select name='' id='modtype' size='1' onchange=\"searchdevice()\">
		<option selected>.*</option>
		</select></td>
	</tr>

	<tr>
		<td nowrap colspan='5'>&nbsp;</td>
	</tr>
	
	<tr>
		<td nowrap colspan='5'>MS-MOD-NEW</td>
	</tr>
</table>
<!--end zu schaltende Geraete -->";

    if ( AttrVal( $Name, 'MSwitch_Modul_Mode', '0' ) ne '1' ) {
        $selectaffectedhtml = MSwitch_Modern_Devices_Template($selectaffectedhtml, $language);
    }
    @translate = MSwitch_UI_TranslationRows('devices', $language, $Name, $selectaffectedhtml);

    if ( $hash->{MSwitch_Init} ne 'define' ) {

        # affected devices   class='block wide' style ='visibility: collapse'
        if ( $savecmds ne "nosave" && $cmdfrombase eq "1" ) {
            $MSSAVED =
"all devicecomands saved <input type=\"button\" id=\"del_savecmd\" value=\"reload\">";
        }
        if ( AttrVal( $Name, 'MSwitch_Help', "0" ) eq '1' ) {
            $MSHELP =
"<input name='info' type='button' value='?' onclick=\"hilfe('affected')\">";
        }

        $MSSECONDSELECT =
"<select style=\"width:700px;\" ondblclick=\"selectdevices('')\" id =\"affected_second_devices\" multiple=\"multiple\" name=\"affected_second_devices\" size=\"6\" >"
          . ""
          . "</select>";

        $MSTHIRDSELECT =
"<select ondblclick=\"deletedevices('')\" id =\"affected_third_devices\" multiple=\"multiple\" name=\"affected_third_devices\" size=\"6\" >"
          . ""
          . "</select>";

        $MSEDIT =
"<input type=\"button\" id=\"aw_great\" value=\"edit list\" onClick=\"javascript:deviceselect();\">";
        $MSMOD =
"<input type=\"button\" id=\"aw_dev\" value=\"modify Devices\" $disable>";

        $MSMODNEW =
"<input type=\"button\" id=\"aw_new_dev\" value=\"modify Devices\" $disable>";

    }

    $selectaffectedhtml =~ s/MS-SAVED/$MSSAVED/g;
    $selectaffectedhtml =~ s/MS-SECONDSELECT/$MSSECONDSELECT/g;
    $selectaffectedhtml =~ s/MS-THIRDSELECT/$MSTHIRDSELECT/g;
    $selectaffectedhtml =~ s/MS-HELP/$MSHELP/g;
    $selectaffectedhtml =~ s/MS-EDIT/$MSEDIT/g;

    $selectaffectedhtml =~ s/MS-MOD-NEW/$MSMODNEW/g;
    $selectaffectedhtml =~ s/MS-MOD/$MSMOD/g;
    # MSW_UI_EXTERNAL_LANGUAGES: neue Sprachen nur sichtbare Beschriftungen uebersetzen.
    if ($language ne 'DE' && $language ne 'EN') {
        $selectaffectedhtml = MSwitch_UI_TranslateHTML($selectaffectedhtml, \@translate);
    } else {
        for (@translate) {
            my ( $wert1, $wert2 ) = split( /->/, $_ );
            $selectaffectedhtml =~ s/$wert1/$wert2/g;
        }
    }
    $selectaffectedhtml =~ s/#/\n/g;
    $ret .=
"<div t='2' id='MSwitchWebAF' nm='$hash->{NAME}' cellpadding='0' style='border-spacing:0px;'>"
      . $selectaffectedhtml
      . "</div>";

####################
    #javascript$jsvarset
    my $triggerdevicehtml = $Triggerdevice;
    $triggerdevicehtml =~ s/\(//g;
    $triggerdevicehtml =~ s/\)//g;

    my $fileend = "x" . rand(1000);
    my $exec1     = 0;
    my $devicetyp = AttrVal( $Name, 'MSwitch_Mode', 'Notify' );

    my $Helpmode = AttrVal( $Name, 'MSwitch_Help', '0' );
    my $Help = '';

    if ( $Helpmode eq '1' || $confdevice eq $Name ) {
        $Help = MSwitch_UI_Help($language);
    }

    if ( $affecteddevices[0] ne 'no_device' and $hash->{MSwitch_Init} ne 'define' ) {
        $exec1 = "1";
    }

    my $javachange = $javaform;
	
	
#	Log3( $Name, 0,  $javachange );
    $javachange =~ s/\n//g;
    $javachange =~ s/\t//g;
    $javachange =~ s/'/\\'/g;



# Log3( $Name, 0,  $javachange );


    my $alldevices                = join( '\',\'', @alldevices );
    my $alldevicesalias           = join( '\',\'', @alldevicesalias );
    my $alldevicestype            = join( '\',\'', @alldevicestype );
    my $alldevicesselected        = join( '\',\'', @alldevicesselected );
    my $alldevicestotrigger       = join( '\',\'', @devicestotrigger );
    my $alldevicestotriggerzusatz = join( '\',\'', @devicestotriggerzusatz );

    $j1 = "<script type=\"text/javascript\">{";
    # MSW_UI_I18N: Sprachdaten fuer die separat geladene MSwitch_Web.js.
    $j1 .= "window.MSwitch_UI_Texts = " . MSwitch_UI_Text_JSON($ui_text) . ";\n";
    # Sichere JSON-Uebergabe des gecachten Hilfetextes, auch mit UTF-8 und HTML.
    # HELP und die alte Marker-Syntax fuer MSwitch_Web.js bleiben kompatibel.
    $j1 .= "var HELP = " . MSwitch_UI_JSON($Help) . ";\n";
    $j1 .= "
	var ALLDEVICESTOTRIGGER=['" . "$alldevicestotrigger" . "'];
	var ALLDEVICESTOTRIGGERZUSATZ=['" . "$alldevicestotriggerzusatz" . "'];
	var DEVICETOTRIGGERSELECT='$devicetotriggerselect';
	var ALLDEVICES=['" . "$alldevices" . "'];
	var ALLDEVICESALIAS=['" . "$alldevicesalias" . "'];
	var ALLDEVICESTYPE=['" . "$alldevicestype" . "'];
	var ALLDEVICESSELECTED=['" . "$alldevicesselected" . "'];
	var HELPMODE = '" . $Helpmode . "';
	var devicename = '" . $Name . "';
	var mswitchname = '" . $Name . "';
	var editevent = window.MSwitch_UI_Texts.EDITEVENT;
	var NOCONDITION = window.MSwitch_UI_Texts.NOCONDITION;
	var CSRF = '" . $FW_CSRF . "';
	var RENAMEBUTTON = window.MSwitch_UI_Texts.RENAMEBUTTON;
	var RELOADBUTTON = window.MSwitch_UI_Texts.RELOADBUTTON;
	var LANGUAGE = '" . $language . "';
	var EXECCMD = window.MSwitch_UI_Texts.EXECCMD;
	var EXEC1 = '" . $exec1 . "';
	var SCRIPTTRIGGERS = '" . $scripttriggers . "';
	var DEVICETYP = '" . $devicetyp . "';
	var TRIGGERDEVICEHTML = '" . $triggerdevicehtml . "';
	var JAVAFORM='" . $javachange . "';
	var HASHINIT = '" . $hash->{MSwitch_Init} . "';
	var UNLOCK ='" . ReadingsVal( $Name, '.lock', 'undef' ) . "';
	var RENAME = '" . $rename . "';
	var DEBUGMODE = '" . $debugmode . "';
	var DISTRIBUTLINES = " . $distributline . ";
	var CONFIGD = '" . $confdevice . "';

	var webwidget= '"
      . AttrVal( $Name, 'MSwitch_use_WebWidgets', $webwidget ) . "';
	
	\$(document).ready(function() {
    \$(window).load(function() {
    loadScript(\"pgm2/MSwitch_Web.js?v=" . $fileend
      . "\", function(){teststart()});
	return;
	}); 
	});
	";

## reset und timeline muss noch in javaweb uebernommen werden aber nicht wichtig !!
    if ( defined $hash->{helper}{tmp}{deleted}
        && $hash->{helper}{tmp}{deleted} eq "on" )
    {
        my $text = MSwitch_Eventlog( $hash, 'timeline' );
        delete $hash->{helper}{tmp}{deleted};
        $j1 .=
"FW_cmd(FW_root+'?cmd=get $Name Eventlog timeline&XHR=1', function(data){FW_okDialog(data)});";
    }
 
    if ( defined $hash->{helper}{tmp}{reset}
        && $hash->{helper}{tmp}{reset} eq "on" )
    {
        delete $hash->{helper}{tmp}{reset};
        my $txt = $ui_text->{reset_warning};
        $txt .=
"<br>&nbsp;<br><center><input type=\"button\" style=\"BACKGROUND-COLOR: red;\" value=\" $ui_text->{reset_button} \" onclick=\" javascript: reset() \">";
        $j1 .= "FW_okDialog(" . MSwitch_UI_JSON($txt) . ");";
    }

    $j1 .= "
	function formsubmit(){	
	var nm = \$(t).attr(\"nm\");
	devices = '';
	$javaform
	devices = devices.replace(/\\(/g,'#[EK1]');
	devices = devices.replace(/\\)/g,'#[EK2]');
	devices = devices.replace(/ /g,'#[sp]');
	devices = devices.replace(/;/g,'#[se]');
	devices = devices.replace(/:/g,'#[dp]');
	devices = devices.replace(/%/g,'#[pr]');
	
	devices = devices.replace(/\t/g,'#[sp]#[sp]#[sp]#[sp]');
	
	devices =  encodeURIComponent(devices);
	var  def = nm+\" detailsraw \"+devices+\" \";
	location = location.pathname+\"?detail=" . $Name . "&cmd=set \"+addcsrf(def);
	}
	";
    {
        $j1 .= "var MSW_IDFILTER_TEXTS = " . MSwitch_UI_Text_JSON($ui_text) . ";\n";
        $j1 .= <<'MSW_IDFILTER_JS';
(function () {
    var toolbar = document.getElementById('mswitch-id-filter');
    if (!toolbar) return;
    var activeId = null;
    var texts = MSW_IDFILTER_TEXTS;
    toolbar.setAttribute('aria-label', texts.filter_aria);

    function rows() {
        return Array.from(document.querySelectorAll("div[t='1'][name='noshow'][idnumber]"))
            .filter(function (row) { return row.getAttribute('nm') === mswitchname; });
    }

    function branchId(row) {
        var select = row.querySelector("select[name^='idreihe']");
        var value = select ? select.value : row.getAttribute('idnumber');
        return /^[0-9]+$/.test(value || '') ? String(Number(value)) : '0';
    }

    function branchColor(row) {
        var select = row.querySelector("select[name^='idreihe']");
        var option = select && select.options[select.selectedIndex];
        var title = row.querySelector('.mswitch-id-title');
        return (option && option.getAttribute('data-mswitch-id-color')) ||
            (title && title.style.color) || 'inherit';
    }

    function hasCommand(row, direction) {
        // Geraetebefehle: 'no_action' und leere Auswahl bedeuten kein CMD.
        // Bei FreeCmd steckt der eigentliche Befehl hingegen im Textfeld;
        // das versteckte Feld cmdon/cmdoff enthaelt dort nur den Platzhalter 'cmd'.
        var select = row.querySelector("select[name^='cmd" + direction + "']");
        if (select) {
            var command = String(select.value || '').trim();
            return command !== '' && command !== 'no_action';
        }
        var code = row.querySelector("textarea[name^='cmd" + direction + "opt']");
        return !!(code && String(code.value || '').trim());
    }

    function applyFilter() {
        // Ausschliesslich CSS-Klassen am aeusseren Div aendern.
        // Keine Formularelemente entfernen, deaktivieren oder deren Werte veraendern.
        rows().forEach(function (row) {
            // Leere Befehlszweige sind immer erreichbar, unabhaengig von ID und
            // urspruenglichem Anzeigestatus. CMD1 und CMD2 muessen beide leer sein.
            var empty = !hasCommand(row, 'on') && !hasCommand(row, 'off');
            var match = empty || (activeId !== null && branchId(row) === activeId);
            row.classList.toggle('mswitch-id-filter-hidden', activeId !== null && !match);
            row.classList.toggle('mswitch-id-filter-match', match);
        });
        Array.from(toolbar.querySelectorAll('input[type="button"][data-filter-id]')).forEach(function (button) {
            var id = button.getAttribute('data-filter-id');
            button.setAttribute('aria-pressed', String(id === (activeId === null ? 'all' : activeId)));
        });
    }

    function renderButtons() {
        var used = new Map();
        rows().forEach(function (row) {
            var id = branchId(row);
            if (!used.has(id)) used.set(id, {color:branchColor(row), count:0});
            used.get(id).count++;
        });
        if (activeId !== null && !used.has(activeId)) activeId = null;

        // Nur den eigenen Buttonbereich neu aufbauen, niemals Befehlszweige.
        toolbar.textContent = '';
        function addButton(id, label, color, tooltip) {
            // Native FHEMWEB-Buttonform wie bei den vorhandenen Bedienelementen.
            var button = document.createElement('input');
            button.type = 'button';
            button.value = label;
            button.title = tooltip;
            button.setAttribute('data-filter-id', id);
            if (color && color !== 'inherit') {
                button.style.setProperty('color', color, 'important');
            }
            button.addEventListener('click', function () {
                activeId = id === 'all' ? null : id;
                applyFilter();
            });
            toolbar.appendChild(button);
        }

        addButton('all', texts.filter_all, null,
            texts.filter_clear);
        Array.from(used.keys()).sort(function (a,b) { return Number(a)-Number(b); }).forEach(function (id) {
            var info = used.get(id);
            var label = id === '0' ? '-' : id;
            var tooltip = id === '0' ? (texts.filter_none) : 'ID ' + id;
            addButton(id, label + ' (' + info.count + ')', info.color, tooltip);
        });
        applyFilter();
    }

    // Nach einer ID-Aenderung die vorhandenen Filter und deren Farben aktualisieren.
    document.addEventListener('change', function (event) {
        if (event.target.matches("select[name^='idreihe']")) {
            var row = event.target.closest("div[t='1'][name='noshow'][idnumber]");
            if (row && row.getAttribute('nm') === mswitchname) renderButtons();
        }
    });

    // Bestehende Funktion zum Anzeigen ausgeblendeter Befehlszweige beibehalten.
    // Vor deren altem Click-Handler den temporaeren ID-Filter zuruecksetzen.
    var showHidden = document.getElementById('aw_show');
    if (showHidden) showHidden.addEventListener('click', function () {
        activeId = null;
        applyFilter();
    }, true);

    renderButtons();
})();
MSW_IDFILTER_JS
    }
    $j1 .= "}</script>";
    my $helpfile = MSwitch_UI_HelpToolbar($Name, $ui_text);

    my $hidecode = "";
    my $inhalt   = "";

    if ( AttrVal( $Name, 'MSwitch_Modul_Mode', "0" ) eq '1' ) {
        my @arraydynsetlist;
        my @arraydynreadinglist = ();

        my $mswitchsetlist = AttrVal( $Name, 'MSwitch_setList', "undef" );
        if ( $mswitchsetlist ne "undef" ) {
            my @dynsetlist = split( / /, $mswitchsetlist );
            for my $test (@dynsetlist) {
                if ( $test =~ m/(.*)\[(.*)\]:?(.*)/ ) {

                    my @found_devices = devspec2array($2);
                    my $s1            = $1;
                    my $s2            = $2;
                    my $s3            = $3;

                    if ( $s3 ne "" ) {
                        @arraydynreadinglist = @found_devices;
                    }
                }
            }
        }

        my $oddeven    = "odd";
        my @readlist   = split( / /, AttrVal( $Name, 'readingList', "" ) );
        my @dynsetlist = split( / /, ReadingsVal( $Name, "Dynsetlist", '' ) );
        @readlist = ( @readlist, @arraydynreadinglist, @dynsetlist );
        for (@readlist) {
            my $setinhalt = ReadingsVal( $Name, $_, '' );

            next if $setinhalt eq "";

            my $settimstamp = ReadingsTimestamp( $Name, $_, '' );

            $inhalt .=
                "<tr class=\""
              . $oddeven
              . "\"><td><div class=\"dname\" data-name=\""
              . $Name . "\">"
              . $_
              . "</div></td>\\
				<td><div class=\"dval\" informid=\""
              . $Name . "-" . $_ . "\">" . $setinhalt . "</div></td>\\
				<td><div informid=\""
              . $Name . "-" . $_ . "-ts\">" . $settimstamp . "</div></td>\\
				</tr>";

            if ( $oddeven eq "odd" ) {
                $oddeven = "even";
                next;
            }
            else {
                $oddeven = "odd";
                next;
            }
        }

        my $testname = "EVENT";

        #display:none
        $hidecode =
          "<div class='makeTable Radingcontainer' style='display:none'></div>";
        $hidecode .= "<script type=\"text/javascript\">{";
        $hidecode .= "
	\$( document ).ready(function() {
    hideall();
	});
	
	function hideall(){
	//	return;
//            \$( \"div:contains(\'"
          . $testname
          . "\')\" ).css('display','none');
//            \$( \"table[data-name|=\'"
          . $testname
          . "\']\" ).css('display','none');
//            \$(\".makeTable.wide.readings\").css('display','none');

var readings  = \$(\".makeTable.wide.readings\").html();
var newreadings = readings.replace(\/[\\r\\n]+\/g, 'TEST');
var myRegEx = new RegExp('<tbody>.*');  
treffer = newreadings.match(myRegEx);
treffer='<table>'+treffer+'</table>';

\$(\".makeTable.Radingcontainer\").html(treffer);
\$(\".block.wide.readings\").html('" . $inhalt . "');

//dreht readings und internals 
//	 var internals = \$(\".makeTable.wide.internals\").html();
//	 var readings  = \$(\".makeTable.wide.readings\").html();
//	 \$(\".makeTable.wide.readings\").html(internals);
//	 \$(\".makeTable.wide.internals\").html(readings);
// -----
	return;
 }
	";
        $hidecode .= "}</script>";
    }

    my @tareadings = keys %{ $data{MSwitch}{$Name}{groups} };
    if ( AttrVal( $Name, 'MSwitch_SysExtension', "0" ) =~ m/(2)/s
        && $data{MSwitch}{$Name}{Ansicht} eq "room" )
    {
        # readingtabelle erstellen
        my $testreading = $hash->{READINGS};
        my $oddeven     = "even";
        my $inhalt      = "";
        my @readlist    = keys %$testreading;

        for (@readlist) {
            my $setinhalt = ReadingsVal( $Name, $_, '' );
            my $settimstamp = ReadingsTimestamp( $Name, $_, '' );
            if ( $_ =~ m/^\..*/s ) { next; }
            $inhalt .=
                "<tr class=\""
              . $oddeven
              . "\"><td><div class=\"dname\" data-name=\""
              . $Name . "\">"
              . $_
              . "</div></td><td><div class=\"dval\" informid=\""
              . $Name . "-"
              . $_ . "\">"
              . $setinhalt
              . "</div></td>"
              . "</tr>";
            if ( $oddeven eq "odd" ) {
                $oddeven = "even";
                next;
            }
            else {
                $oddeven = "odd";
                next;

            }
        }
        my $table = "";
        if ( $system ne "" ) {
            $table =
"<br><div class='makeTable Radingcontainer' style='display:none'><table>$inhalt</table></div>";
        }
        return "$info$comsystem$offlinemsg$system$table";
    }
















    # aktualisiere statecounter
    if ( $devicemode ne "Notify" ) {
        my $oldstate = ReadingsVal( $Name, "state", 'undef' );
        my $virtcmd = $oldstate;
        MSwitch_Set_Statecounter( $Name, $oldstate, $virtcmd );
    }

    my $modmode;
    if ( AttrVal( $Name, 'MSwitch_Modul_Mode', "0" ) eq '1' ) {
        # The hidden form is required by module-mode widgets and shared handlers.
        my $hidden_form = "<table style='display:none'><tr><td>$ret<br>$detailhtml</td></tr></table>";
        $modmode = MSwitch_Modern_Layout($ret, $detailhtml, $hash, $language,
            $expertmode, $devicemode, $system, 1, $confdevice) . $hidden_form;
        $system = '';
    } else {
        $modmode = MSwitch_Modern_Layout($ret, $detailhtml, $hash, $language,
            $expertmode, $devicemode, $system, 0, $confdevice);
        $system = '';
        # Erst den unveraenderten alten Initialisierer ausfuehren, anschliessend die Tabs aktivieren.
        $j1 =~ s{function\(\)\{teststart\(\)\}}{function(){teststart(); if (window.MSwitch_Modern_Init) window.MSwitch_Modern_Init();}};
        $j1 =~ s{(var  def = nm\+" detailsraw "\+devices\+" ";)}{$1\n\tif (window.MSwitch_Modern_Remember_View) window.MSwitch_Modern_Remember_View();};
    }
    my $native_settings_end = $modmode =~ /id='msw-modern-root'/
        ? "<span id='msw-native-settings-end' hidden></span>" : '';
    my $native_settings_spacer = $native_settings_end ne '' ? "<br class='msw-native-settings-spacer'>" : '<br>';
    return "$debughtml$offlinemsg$system$modmode$helpfile$native_settings_spacer$j1$hidecode$native_settings_end";
}


# Dateien: www/MSwitch/MSwitch_Language_<Sprachcode>.txt (UTF-8).
# [ui], [branches], [trigger], [events], [triggerdetails], [devices], [wizard]:
# Je Zeile Schluessel->Text; im Text sind weitere -> erlaubt.
# [help] ist optional und steht am Dateiende. Danach folgt der bisherige
# mehrzeilige Hilfetext mit unveraenderten Themen-/Befehlsmarkern.
# Kein eval der Inhalte, keine gesonderten Hilfe-Dateizugriffe.
sub MSwitch_UI_LoadLanguages {
    my ($dir) = @_;
    my %loaded;
    my $report = '';
    if (opendir(my $dh, $dir)) {
        my @files = sort readdir($dh);
        closedir($dh);
        for my $file (@files) {
            next unless $file =~ /\AMSwitch_Language_([A-Z]{2,3}(?:[-_][A-Z0-9]{2,8})*)\.txt\z/i;
            my $lang = uc($1);
            my $path = "$dir/$file";
            next unless -f $path;
            if (exists $loaded{$lang}) {
                $report .= "!!!  -> duplicate language $lang ($path) ignored\n";
                next;
            }
            if (!open(my $fh,'<:raw',$path)) {
                $report .= "!!!  -> language $lang ($path) not readable\n";
                next;
            } else {
                my $raw;
                { local $/; $raw = <$fh>; }
                close($fh);
                $raw = '' unless defined $raw;
                $raw =~ s/\A\xEF\xBB\xBF//; # optional UTF-8 BOM
                require Encode;
                my $valid = eval {
                    my $copy = $raw;
                    Encode::decode('UTF-8',$copy,Encode::FB_CROAK());
                    1;
                };
                if (!$valid) {
                    $report .= "!!!  -> language $lang ($path) invalid UTF-8\n";
                    next;
                }
                my (%ui,%rows,%seen,%wizard);
                my @help_lines;
                my $section = '';
                my ($count,$bad) = (0,0);
                for my $line (split /\n/, $raw, -1) {
                    $line =~ s/\r$//; # Windows-Zeilenenden
                    # [help] ist ein Rohtextabschnitt. Leerzeilen, HTML, Kommentare,
                    # Pfeile und eckige Klammern in Beispielen bleiben erhalten.
                    if ($section eq 'help') {
                        push @help_lines, $line;
                        next;
                    }
                    next if $line =~ /\A\s*(?:#.*)?\z/;
                    if ($line =~ /\A\s*\[([a-z]+)\]\s*\z/) {
                        $section = $1;
                        next;
                    }
                    if ($section !~ /\A(?:ui|branches|trigger|events|triggerdetails|devices|wizard)\z/
                        || $line !~ /->/) { $bad++; next; }
                    my ($key,$value) = split /->/, $line,2;
                    if (!length($key) || $key =~ /\A\s*\z/ || $seen{$section}{$key}++) {
                        $bad++; next;
                    }
                    if ($section eq 'ui' || $section eq 'wizard') {
                        if ($key !~ /\A[A-Za-z][A-Za-z0-9_]*\z/) { $bad++; next; }
                        if ($section eq 'wizard') { $wizard{$key} = $value; }
                        else { $ui{$key} = $value; }
                    } else {
                        push @{$rows{$section}}, [$key,$value];
                    }
                    $count++;
                }
                if (!%ui) {
                    $report .= "!!!  -> language $lang ($path) no [ui] entries, ignored\n";
                    next;
                }
                my $help = join "\n", @help_lines;
                # Nur tatsaechliche Hilfe-Inhalte zaehlen; ein leerer Abschnitt
                # oder Kommentarhinweis kann eine Uebersetzung vorbereiten.
                my $has_help = $help =~ /^\s*<-\s+[A-Za-z0-9_]+-\s*$/m;
                $loaded{$lang} = {ui=>\%ui,rows=>\%rows,wizard=>\%wizard};
                $loaded{$lang}{help} = $help if $has_help;
                $report .= "     -> language $lang ($path) loaded: $count entries";
                $report .= $has_help ? ", help included" : ", no help (fallback if available)";
                $report .= " ($bad invalid/duplicate rows ignored)" if $bad;
                $report .= "\n";
            }
        }
    } else {
        $report .= "!!!  -> language directory ($dir) not readable\n";
    }

    # EN, DE, danach alphabetisch. Nur erfolgreich geladene Dateien anbieten.
    @MSwitch_UI_Available = sort {
        ($a eq 'EN' ? 0 : $a eq 'DE' ? 1 : 2) <=>
        ($b eq 'EN' ? 0 : $b eq 'DE' ? 1 : 2) || $a cmp $b
    } keys %loaded;
    $MSwitch_UI_Default = exists($loaded{EN}) ? 'EN'
        : exists($loaded{DE}) ? 'DE' : (@MSwitch_UI_Available ? $MSwitch_UI_Available[0] : 'EN');
    $MSwitch_UI_AttrSpec = 'MSwitch_Language'
        . (@MSwitch_UI_Available ? ':' . join(',', @MSwitch_UI_Available) : '');
    $report .= "!!!  -> no language files loaded; UI keys / native captions used\n" unless @MSwitch_UI_Available;
    $report .= "     -> language selection: $MSwitch_UI_AttrSpec; default $MSwitch_UI_Default\n";

    # Die Namen sind lediglich Schluessel, keine eingebetteten Uebersetzungen.
    # Bei fehlenden Dateien bleiben alle Texte definiert, auch ohne Fallbackdatei.
    my @required = qw(
        ATERROR CLEARLOG CLEARWINDOW CONDTRUE CONDTRUE1 DELAYDELETE DUMMYMODE
        EDITEVENT EXECCMD EXECUTEDCMD HELPNEEDED INACTIVE INCOMMINGSTRING INHALT
        KLAMMERFEHLER KLARZEITEN LOOPTEXT MSADDDISTRI MSDELETE MSDISTRIBUTOREVENT MSDISTRIBUTORTEXT
        MSSAVEDISTRI NOCONDITION NOREADING NOSPACE NOTIMER OFFLINE PROTOKOLL2
        PROTOKOLL3 READINGSTATE RELOADBUTTON RENAMEBUTTON SCHALTZEIT STATEMENTPERL STOPLOG
        SYNTAXERROR SYSTEMZEIT VERSIONCONFLICT WARNINGS WARNINGSOUT WRONGCONFIG WRONGSPEC1
        WRONGSPEC2 autoscroll branch_collapse branch_expand branches
        command_label condition_heading condition_label debug2 debug3
        development style_modern device_controls devices_add devices_remove diagnosis_heading edited event_heading
        execute_id expert filter_all filter_aria filter_clear filter_none js_condition1
        js_condition2 js_delay1 js_delay2 js_delete js_doubleclick js_dsi js_events_live
        js_forum_link js_help js_help_enable js_help_enabled js_help_link js_help_missing js_help_text
        js_hide js_icon js_installconf js_openconf js_rawdef js_reload_page js_repeatdelay
        js_repeats js_reset js_restore js_show js_trigger_off js_trigger_on js_trigger_same
        js_truncated js_undo js_var_1 js_var_10 js_var_11 js_var_12 js_var_13
        js_var_14 js_var_15 js_var_16 js_var_17 js_var_18 js_var_19 js_var_2
        js_var_20 js_var_21 js_var_22 js_var_23 js_var_24 js_var_3 js_var_4
        js_var_5 js_var_6 js_var_7 js_var_8 js_var_9 js_vars js_widget_error
        js_yes log_clear log_delete log_heading module normal reading_ident
        required_version reset_button reset_warning route_title routes save_changes section_devices
        section_distributor section_events section_trigger section_triggerdetails sort_none sort_priority sort_show
        statistics_heading statistics_loading statistics_error
        disclosure_expand_all disclosure_collapse_all
        triggerdetails_unavailable triggerdetails_unavailable_dummy
        branches_unavailable branches_unavailable_dummy
        view_mobile view_desktop
        tab_actions tab_diagnosis tab_distributor tab_trigger tab_lock tab_unlock tab_all tab_lock_all tab_unlock_all time_hint timing_mode timing_value
        toggle_cmd trigger_or_self trigger_source try_update
    );
    my %fallback = map { $_ => "[$_]" } @required;
    # Wenn EN nicht vorhanden, die erste vorhandene Sprache als Notfallbasis.
    my $fallback_code = $MSwitch_UI_Default;
    if (exists $loaded{$fallback_code}) {
        %fallback = (%fallback, %{$loaded{$fallback_code}{ui}});
    }
    my @wizard_required = qw(
        title nameTitle nameHint name triggerTitle1 triggerTitle2 actionTitle1
        actionTitle2 sharedSource kind kindEvent kindTime source events
        eventHint readings refresh event matchHint clock days
        daily weekdays weekend timeHint actionTitle target command
        argument review safeHint openDevice cancel back next
        create choose none loading step invalidEvent invalidTime
        invalidAction requestError created range noCommands creating mode
        modeNotify modeFull modeDummy confirmReplace restricted stale kindBoth kindManual
        manualHint exact anyReading match readingName anyHint schedule
        fixed intervalSchedule randomSchedule moreTimes clock2 clock3 from
        to intervalMinutes rangeHint customDays day1 day2 day3
        day4 day5 day6 day7
        windowFrom windowTo action1 action2 action3 actionOptions delayHint
        delaySeconds checkCondition checkBefore checkBoth checkAfter conditionEnabled condDevice
        comparison opEq opNe opNumEq opNumNe opLt opLe
        opGt opGe comparisonValue actionWindowHint repeatCount repeatSeconds repeatCheck
        repeatHint stopFollowing addAction removeAction expertHint
        random anyValue seconds delayLabel conditionLabel repeatLabel stopLabel
        invalidDays invalidWindow manual invalidReading checkLabel repeatCheckLabel disabled
        fullOn fullOff minutesAbbr transportUnavailable transportTimeout invalidResponse invalidConfiguration
        errMissingTrigger errTriggerType errTriggerDevice errEventMatch errReading errEvent errDays
        errSchedule errTimesCount errTime errDuplicateTime errTimeWindow errInterval errWindow
        errMissingAction errTarget errCommand errUnavailableCommand errArgument errNoArgument errChooseArgument
        errNumericArgument errSliderStep errEnterArgument errDelay errDelayCheck errRepeatCount errRepeatInterval
        errRepeatCheck errStop errRepeatDelay errStopDelayRepeat errReadingCondition errConditionDevice errComparison
        errComparisonValue errTextComparison errNumericComparison errDevice errRequest errName errMode
        errBothBranches errActionCount errFeedback errEventOverlap errTimeOverlap errConfirmation
        errPreview errRestricted errStale errDisable errChangeMode errExpert errNotFound
        errUnknownRequest errGeneratorRequest
    );
    my %wizard_fallback = map { $_ => "[$_]" } @wizard_required;
    # A missing translation falls back to EN, then DE, then the selected default.
    for my $fallback_lang ($MSwitch_UI_Default, 'DE', 'EN') {
        next unless exists $loaded{$fallback_lang};
        my $entries = $loaded{$fallback_lang}{wizard} // {};
        for my $key (keys %$entries) {
            $wizard_fallback{$key} = $entries->{$key} if length($entries->{$key});
        }
    }
    %MSwitch_UI_WizardCache = ();
    for my $lang (@MSwitch_UI_Available ? @MSwitch_UI_Available : ('EN')) {
        my %texts = %wizard_fallback;
        my $entries = $loaded{$lang}{wizard} // {};
        for my $key (keys %$entries) {
            $texts{$key} = $entries->{$key} if length($entries->{$key});
        }
        $MSwitch_UI_WizardCache{$lang} = \%texts;
    }
    %MSwitch_UI_TextCache = ();
    %MSwitch_UI_RowCache = ();
    %MSwitch_UI_HelpCache = ();
    for my $lang (@MSwitch_UI_Available) {
        next unless defined $loaded{$lang}{help};
        my @lines = split /\n/, $loaded{$lang}{help}, -1;
        # Die bisherige JavaScript-Hilfe erkennt "->" als Themenende.
        # Pfeile innerhalb von Hilfetexten (z.B. AVG-Syntax) als HTML-Entity
        # uebergeben; alleinstehende Themen-Endmarker bleiben unveraendert.
        for my $line (@lines) {
            next if $line =~ /\A[ \t]*->[ \t]*\z/;
            $line =~ s/->/-&gt;/g;
        }
        $MSwitch_UI_HelpCache{$lang} = join '#[LINE]', @lines;
    }
    for my $lang (@MSwitch_UI_Available ? @MSwitch_UI_Available : ('EN')) {
        my %texts = (%fallback, %{ $loaded{$lang}{ui} // {} });
        $MSwitch_UI_TextCache{$lang} = \%texts;
        # Nur einmal zusammenstellen: Reihenfolge der bestehenden Tabellen erhalten.
        # Nicht belegte Beschriftungen bleiben englische Quelltexte.
        for my $section (qw(branches trigger events triggerdetails devices)) {
            my @selected = @{ $loaded{$lang}{rows}{$section} // [] };
            my %has = map { $_->[0] => 1 } @selected;
            push @selected, grep { !$has{$_->[0]}++ } @{ $loaded{EN}{rows}{$section} // [] };
            $MSwitch_UI_RowCache{$lang}{$section} = [ grep { $_->[0] ne $_->[1] } @selected ];
        }
    }
    return $report;
}

sub MSwitch_UI_Language {
    my ($name) = @_;
    my $lang = uc(AttrVal($name, 'MSwitch_Language', AttrVal('global','language','EN')) // 'EN');
    return exists $MSwitch_UI_TextCache{$lang} ? $lang : $MSwitch_UI_Default;
}

sub MSwitch_UI_Texts {
    my ($language) = @_;
    return $MSwitch_UI_TextCache{$language} // $MSwitch_UI_TextCache{$MSwitch_UI_Default};
}

sub MSwitch_UI_WizardTexts {
    my ($language) = @_;
    return $MSwitch_UI_WizardCache{$language // ''} // $MSwitch_UI_WizardCache{$MSwitch_UI_Default} // {};
}
sub MSwitch_Generator_LocalizeError {
    my ($name,$error) = @_;
    return $error unless defined($error) && $error ne '';
    # Keep branch/action identifiers while translating a stable error key.
    # Foreign errors from native FHEM callbacks must remain untouched.
    return $error unless $error =~ /\A((?:CMD[12](?: \/ [123])?: )?)(err[A-Za-z0-9_]+)\z/;
    my ($prefix,$key) = ($1,$2);
    my $texts = MSwitch_UI_WizardTexts(MSwitch_UI_Language($name));
    return $prefix . ($texts->{$key} // "[$key]");
}

# Hilfeleiste unterhalb der modernen Ansicht.
# Nur die Beschriftung wird uebersetzt; die FHEM-Themen bleiben unveraendert.
sub MSwitch_UI_HelpToolbar {
    my ($name, $texts) = @_;
    return '' unless AttrVal($name, 'MSwitch_Help', '0') eq '1';

    my $label = $texts->{js_help};
    $label = 'Help' if !defined($label) || $label eq '' || $label eq '[js_help]';
    $label = MSwitch_Modern_Escape($label);

    my $html = <<'MSW_HELP_TOOLBAR_CSS';
<style type="text/css">
.msw-help-toolbar {
    display:flex; flex-wrap:wrap; align-items:center; gap:8px;
    box-sizing:border-box; width:100%; min-width:0;
    margin:10px 0 0; padding:9px 12px;
    border:1px solid currentColor;
    border-color:color-mix(in srgb,currentColor 23%,transparent);
    border-radius:9px; background:transparent;
    background:color-mix(in srgb,currentColor 4%,transparent);
    color:inherit;
}
.msw-help-toolbar input[type="button"] {
    box-sizing:border-box; flex:0 1 auto; min-height:34px;
    max-width:100%; margin:0; padding:6px 13px;
    font:inherit; font-size:13px; line-height:1.35;
    color:inherit; background:transparent;
    border:1px solid currentColor;
    border-color:color-mix(in srgb,currentColor 30%,transparent);
    border-radius:6px; cursor:pointer;
}
.msw-help-toolbar input[type="button"]:hover {
    background:color-mix(in srgb,currentColor 9%,transparent);
}
.msw-help-toolbar input[type="button"]:focus-visible {
    outline:2px solid currentColor; outline-offset:2px;
}
@media (max-width:720px) {
    .msw-help-toolbar input[type="button"] {min-height:44px;}
}
</style>
MSW_HELP_TOOLBAR_CSS
    $html .= <<'MSW_MODERN_HELP_TOOLBAR_CSS';
<style type="text/css">
.msw-help-toolbar.msw-help-toolbar-modern {
 display:grid;grid-template-columns:repeat(3,minmax(0,1fr));gap:7px;
 background:var(--msw-card,transparent);color:var(--msw-ink,inherit);
 border-color:var(--msw-border,currentColor);padding:8px;
}
.msw-help-toolbar.msw-help-toolbar-modern input[type="button"] {
 width:100%;min-width:0;min-height:36px;margin:0;padding:6px 5px;
 background:transparent!important;color:var(--msw-accent,inherit)!important;
 border:1px solid var(--msw-border,currentColor)!important;
 border-radius:6px!important;font-weight:600;white-space:normal;
}
.msw-help-toolbar.msw-help-toolbar-modern input[type="button"]:hover {background:var(--msw-soft,transparent)!important}
@media (max-width:720px) {.msw-help-toolbar.msw-help-toolbar-modern input[type="button"] {min-height:44px}}
</style>
MSW_MODERN_HELP_TOOLBAR_CSS
    my $toolbar_class = 'msw-help-toolbar msw-help-toolbar-modern';
    $html .= "<div class='$toolbar_class' role='group' aria-label='$label'>";
    for my $topic (qw(set get attr)) {
        my $caption = ucfirst($topic);
        my $topic_label = $texts->{"help_topic_$topic"} // $caption;
        my $accessible = MSwitch_Modern_Escape(($texts->{js_help} // 'Help') . ' · ' . $topic_label);
        $html .= qq{<input type='button' value='&#9432; $label $caption' aria-label='$accessible' title='$accessible' onclick="hilfe('$topic')">};
    }
    $html .= "</div>";
    return $html;
}

sub MSwitch_UI_Help {
    my ($language) = @_;
    # Primaer die gewaehlte Sprache, sonst EN, DE, weitere geladene Sprache.
    # Die Attributauswahl bleibt ausschliesslich an gueltige Sprachdateien
    # gebunden; ein fehlender Hilfetext macht keine Sprache ungueltig.
    for my $lang ($language, 'EN', 'DE', @MSwitch_UI_Available) {
        next unless defined $lang;
        return $MSwitch_UI_HelpCache{$lang}
            if exists $MSwitch_UI_HelpCache{$lang};
    }
    return '';
}

sub MSwitch_UI_TranslationRows {
    my ($section,$language,$name,$custom) = @_;
    # Rueckwaertskompatibilitaet fuer eigene Develop-Vorlagen. Standardvorlagen
    # enthalten keine Sprachdaten mehr; daher wird hier nur im RAM nachgesehen.
    if (defined $custom && $custom =~ /start:textersetzung:/) {
        my $tag = $language eq 'DE' ? 'ger' : $language eq 'EN' ? 'eng' : $language eq 'RU' ? 'rus' : lc($language);
        my $block;
        if ($custom =~ /start:textersetzung:\Q$tag\E(.*?)end:textersetzung:\Q$tag\E/s) {
            $block = $1;
        } elsif ($custom =~ /start:textersetzung:eng(.*?)end:textersetzung:eng/s) {
            $block = $1;
        }
        if (defined $block) {
            return grep { /->/ } split /\r?\n/, $block;
        }
        return ();
    }
    my $rows = $MSwitch_UI_RowCache{$language}{$section}
        // $MSwitch_UI_RowCache{$MSwitch_UI_Default}{$section} // [];
    # $Name wurde frueher in der Perl-HTML-Vorlage interpoliert. Ersetze nur
    # diesen definierten Platzhalter in der geladenen Kopie, niemals eval.
    return map {
        my ($key,$value) = @$_;
        $key =~ s/\$Name\b/$name/g;
        $value =~ s/\$Name\b/$name/g;
        "$key->$value";
    } @$rows;
}

# Quelltext und bestehende FHEM-Ausgabe verwenden UTF-8-Bytes (kein global host
# use utf8). Nur die eigenen Sprachdaten fuer JS in Unicode konvertieren.
# ASCII-JSON verhindert </script>-Ausbruch und Encoding-Probleme.
sub MSwitch_UI_JSON {
    my ($value) = @_;
    require Encode;
    my $decoded;
    if (ref($value) eq 'HASH') {
        my %decoded = map {
            my $v = $value->{$_};
            $_ => (utf8::is_utf8($v) ? $v : Encode::decode('UTF-8',$v))
        } keys %$value;
        $decoded = \%decoded;
    } else {
        $value = '' unless defined $value;
        $decoded = utf8::is_utf8($value) ? $value : Encode::decode('UTF-8',$value);
    }
    my $json = JSON->new->ascii->canonical->allow_nonref->encode($decoded);
    $json =~ s/</\\u003c/g;
    $json =~ s/>/\\u003e/g;
    $json =~ s/&/\\u0026/g;
    return $json;
}
sub MSwitch_UI_Text_JSON {
    return MSwitch_UI_JSON($_[0]);
}

# Legacy-Beschriftungen neuer Sprachen gezielt uebersetzen: keine freien Eingaben,
# Befehlsargumente, dynamischen Optionen oder JavaScript-Handler ersetzen.
# Die beiden bisherigen Sprachen behalten ihren bisherigen Ersetzungsweg.
sub MSwitch_UI_TranslateLabel {
    my ($text,$labels) = @_;
    return $text if !defined $text;
    my ($before,$body,$after) = $text =~ /\A((?:\s|&nbsp;)*)(.*?)((?:\s|&nbsp;)*)\z/s;
    return $text unless defined $body;
    return $before . $labels->{$body} . $after if exists $labels->{$body};
    # Sichtbare Anzahl beim Button 'show hidden cmds (N)' erhalten.
    if ($body =~ /\A(show hidden cmds)( \(\d+\))\z/ && exists $labels->{$1}) {
        return $before . $labels->{$1} . $2 . $after;
    }
    # Zwei bekannte zusammengesetzte statische Labels.
    if ($body =~ /\A(CMD[12]: )(long code - press info for more details)\z/ && exists $labels->{$2}) {
        return $before . $1 . $labels->{$2} . $after;
    }
    return $text;
}

sub MSwitch_UI_TranslateHTML {
    my ($html,$rows) = @_;
    my %labels;
    for my $row (@$rows) {
        my ($key,$value) = split /->/, $row, 2;
        $labels{$key} = $value if defined($key) && defined($value);
    }
    return $html unless keys %labels;
    my $in_select = 0;
    my $known_select = 0;
    my $option_has_value = 0;
    my $protected_span = 0;
    # Ein Token pro Tag inkl. quotierter Attribute. Kommentare, CSS, JS und
    # Textareas bleiben unveraendert. Kein erneutes Parsen/Serialisieren des HTML.
    $html =~ s{(<!--.*?-->|<(?:textarea|script|style)\b(?:[^"'<>]|"[^"]*"|'[^']*')*>.*?</(?:textarea|script|style)\s*>|<(?:[^"'<>]|"[^"]*"|'[^']*')*>|[^<]+|<)}{
        my $token = $1;
        if ($token =~ /\A<select\b/i) {
            $in_select = 1;
            $known_select = $token =~ /\b(?:name=['"](?:onatdelay|offatdelay)[^'"]*['"]|id=['"]sort['"])/i;
        } elsif ($token =~ /\A<option\b/i) {
            $option_has_value = $token =~ /\svalue\s*=/i;
        } elsif ($token =~ /\A<\/option\b/i) {
            $option_has_value = 0;
        } elsif ($token =~ /\A<\/select\b/i) {
            $in_select = $known_select = $option_has_value = 0;
        } elsif ($token =~ /\A<span\b[^>]*\bmswitch-id-title\b/i) {
            $protected_span = 1;
        } elsif ($token =~ /\A<\/span\b/i) {
            $protected_span = 0;
        } elsif ($token =~ /\A<td\b/i && $token =~ /\scut\s*=/i) {
            $token =~ s{(\s+text\s*=\s*)(['"])(CMD[12]: long code - press info for more details)\2}{$1.$2.MSwitch_UI_TranslateLabel($3,\%labels).$2}gsei;
        } elsif ($token =~ /\A<input\b/i && $token =~ /\btype\s*=\s*['"]button['"]/i) {
            # showedit benutzt text1/text2 auch beim spaeteren Umschalten.
            $token =~ s{(\s+)([\w:-]+)(\s*=\s*)(['"])(.*?)\4}{
                my ($space,$attr,$eq,$quote,$value) = ($1,$2,$3,$4,$5);
                $value = MSwitch_UI_TranslateLabel($value,\%labels) if $attr =~ /\A(?:value|text1|text2)\z/i;
                $space.$attr.$eq.$quote.$value.$quote;
            }gsei;
        } elsif ($token !~ /\A</ && !$protected_span && (!$in_select || ($known_select && $option_has_value))) {
            $token = MSwitch_UI_TranslateLabel($token,\%labels);
        }
        $token;
    }gsei;
    return $html;
}

# Only the preview is read-only. The guarded apply endpoint writes to the
# existing device, retaining its original name, FUUID and existing attributes.
sub MSwitch_Generator_Name_OK {
    my ($name) = @_;
    return defined($name) && !ref($name)
        && $name =~ /\A[A-Za-z0-9_][A-Za-z0-9_.-]{0,79}\z/
        && $name !~ /\A(?:global|all_events|no_trigger|no_device|MSwitch_Self|FreeCmd|HEX)\z/
        && $name !~ /-AbsCmd/;
}

# V8: called only for automatic initial setup. The manual Get is independent.
# Match native initial/reset configuration, not transient runtime readings.
# Existing blank devices remain eligible even after a FHEM restart/reload.
sub MSwitch_Generator_IsBlank {
    my ($hash) = @_;
    return 0 unless ref($hash) eq 'HASH' && ($hash->{TYPE} // '') eq 'MSwitch';
    my $name = $hash->{NAME};
    return 0 unless MSwitch_Generator_Name_OK($name);
    return 0 unless ReadingsVal($name, '.First_init', '') eq 'done';
    return 0 unless ReadingsVal($name, '.V_Check', '') eq $vupdate;
    return 0 if ($hash->{helper}{mode} // '') ne '';
    return 0 if AttrVal($name, 'MSwitch_Modul_Mode', '0') ne '0';
    return 0 if AttrVal($name, 'MSwitch_Mode', $startmode) ne $startmode;
    return 0 if defined($hash->{DEF}) && $hash->{DEF} =~ /\S/ && $hash->{DEF} !~ /\A\s*(?:no_device|no_trigger|# no_device)\s*\z/;
    return 0 if ReadingsVal($name, '.msconfig', '0') ne '0';

    my %empty = (
        '.Trigger_device' => ['', 'no_device', 'no_trigger'],
        '.Device_Affected' => ['', 'no_device'],
        '.Device_Affected_Details' => ['', 'no_device'],
        '.Device_Affected_Details_new' => ['', 'no_device', MSwitch_Hex('no_device')],
        '.Device_Events' => ['', 'no_trigger'],
        '.Trigger_log' => ['', 'off'],
        '.Trigger_on' => ['', 'no_trigger'],
        '.Trigger_off' => ['', 'no_trigger'],
        '.Trigger_cmd_on' => ['', 'no_trigger'],
        '.Trigger_cmd_off' => ['', 'no_trigger'],
        '.Trigger_condition' => ['', 'no_device', MSwitch_Hex('no_device')],
        '.Trigger_Whitelist' => [''],
        '.Distributor' => [''],
        '.sysconf' => [''],
        '.lock' => ['', '0'],
        '.info' => [''],
        '.change' => [''],
        '.change_inf' => [''],
        '.sortby' => ['', 'name', 'priority'],
        '.msconfig' => ['', '0']
    );
    for my $i (1..5) { $empty{'.Trigger_time_'.$i} = ['']; }
    for my $reading (keys %empty) {
        next if $reading eq '.sortby'; # created by rendering, not setup
        my $value = ReadingsVal($name, $reading, '');
        return 0 unless grep { $value eq $_ } @{$empty{$reading}};
    }

    # Refuse unknown nonempty hidden configuration fields; exclude the
    # documented runtime/UI fields that MSwitch itself can produce.
    for my $reading (keys %{$hash->{READINGS} || {}}) {
        next unless $reading =~ /^\./;
        next if exists($empty{$reading})
            || $reading =~ /\A\.(?:First_init|V_Check|associatedWith|sortby)\z/;
        my $value = ReadingsVal($name, $reading, '');
        return 0 if $value ne '';
    }

    # Defaults from Define/ResetDevice plus the optional global config device.
    # Presentation-only preferences do not constitute an automation.
    my %base = (
        MSwitch_INIT => 'save', MSwitch_Eventhistory => '0',
        MSwitch_Safemode => "$startsafemode", MSwitch_Help => '0',
        MSwitch_Debug => '0', MSwitch_Expert => '0', MSwitch_Delete_Delays => '1',
        MSwitch_Include_Devicecmds => '1', MSwitch_Include_Webcmds => '0',
        MSwitch_Include_MSwitchcmds => '0', MSwitch_Extensions => '0',
        MSwitch_Mode => $startmode, MSwitch_generate_Events => "$MSwitch_generate_Events",
        MSwitch_Ignore_Types => join(' ', @doignore),
        disable => '0'
    );
    my %inherited;
    my @config = devspec2array("TYPE=MSwitch:FILTER=.msconfig=1");
    if (@config && $defs{$config[0]} &&
        ReadingsVal($config[0], 'status', '') eq 'settings_anwenden') {
        %inherited = %{MSwitch_ConfigAttr_Inherited($config[0])};
    }
    for my $key (keys %{$attr{$name} || {}}) {
        next if MSwitch_UI_RetiredAttr($key) || $key =~ /\A(?:room|alias|group|icon|devStateIcon|comment|MSwitch_Language)\z/;
        my $value = $attr{$name}{$key} // '';
        next if exists($base{$key}) && $value eq $base{$key};
        next if exists($inherited{$key}) && $value eq $inherited{$key};
        return 0; # any other non-default attribute is a configuration change
    }
    return 1;
}


sub MSwitch_Generator_Eligible {
    my ($hash) = @_;
    return 0 unless ref($hash) eq 'HASH' && ($hash->{TYPE}//'') eq 'MSwitch';
    my $name = $hash->{NAME};
    return 0 unless MSwitch_Generator_Name_OK($name);
    return 0 if AttrVal($name,'MSwitch_Modul_Mode','0') ne '0';
    return 0 if ReadingsVal($name,'.msconfig','0') ne '0' || ReadingsVal($name,'.change','') ne '';
    return 0 if ($hash->{helper}{mode}//'') ne '';
    return 1;
}

# No change to helper config or to initial setup detection; no visibility request
# is consumed here. The old explicit Set command remains compatible.
sub MSwitch_Generator_LegacySetChoice {
    my ($hash) = @_;
    my %candidate = %$hash;
    $candidate{helper} = { %{$hash->{helper} || {}} };
    delete $candidate{helper}{mode} if ($candidate{helper}{mode}//'') eq 'absorb';
    return MSwitch_Generator_Eligible(\%candidate) ? '' : 'wizard:noArg';
}

# A request is deliberately ephemeral and is consumed only in the Modern renderer.
# No persistent reading/attribute, and no global switch shared by other devices.
sub MSwitch_Generator_Open {
    my ($hash,@args) = @_;
    my $name = $hash->{NAME};
    return MSwitch_Generator_LocalizeError($name,'errAssistantUnavailable')
        if @args || !MSwitch_Generator_Eligible($hash);
    $hash->{helper}{generatorV8Next} = time + 120;
    my $texts = MSwitch_UI_WizardTexts(MSwitch_UI_Language($name));
    # FHEMWEB longpoll reloads only the detail page matching this device.
    # Other frontends/disabled longpoll can follow the returned link or refresh.
    if (defined &FW_directNotify) {
        my $js = "(function(){var r=document.getElementById('msw-modern-root');if(r&&r.getAttribute('data-msw-device')==='$name'){window.location.reload();}})()";
        FW_directNotify("FILTER=$name", "#FHEMWEB:WEB", $js, "");
    }
    my $label = MSwitch_Modern_Escape($texts->{manualOpen});
    my $hint = MSwitch_Modern_Escape($texts->{manualRefresh});
    return "<html><a href='?detail=$name'>$label</a><p>$hint</p></html>";
}

sub MSwitch_Generator_Visibility {
    my ($hash) = @_;
    return 0 unless MSwitch_Generator_Eligible($hash);
    my $until = delete $hash->{helper}{generatorV8Next};
    return 2 if defined($until) && $until >= time; # manual: open immediately
    return MSwitch_Generator_IsBlank($hash) ? 1 : 0;
}

# Selection is only a request to render the selected workflow. Existing ATs,
# notifies and existing MSwitch configuration are never changed here.
sub MSwitch_Generator_Legacy_Request {
    my ($hash,$selection,$confirmation,@rest) = @_;
    my $name = $hash->{NAME};
    my $err = '';
    if (@rest || !defined($selection) || $selection !~ /\A(?:at|notify|config|wizard)\z/ || ($confirmation//'') ne 'confirmed') {
        $err = 'errGeneratorRequest';
    } elsif (!MSwitch_Generator_Eligible($hash) || !MSwitch_Generator_CanApply($hash)) {
        $err = 'errRestricted';
    } elsif ($selection eq 'wizard' && !MSwitch_Generator_IsBlank($hash)) {
        $err = 'errLegacyWizardBlank';
    }
    return MSwitch_Generator_LocalizeError($name,$err) if $err ne '';
    $hash->{helper}{generatorV8LegacyNext} = { selection=>$selection, until=>time+120 };
    return undef;
}

sub MSwitch_Generator_Legacy_Cancel {
    my ($hash) = @_;
    # Only undo the absorb mode that THIS entry point created; old set wizard is untouched.
    if (my $saved = delete $hash->{helper}{generatorV8Absorb}) {
        if (($hash->{helper}{mode}//'') eq 'absorb') {
            delete $hash->{helper}{mode};
            delete $hash->{helper}{modesince};
            if ($saved->{exists}) { $hash->{NOTIFYDEV} = $saved->{value}; }
            else { delete $hash->{NOTIFYDEV}; }
        }
    }
    delete $hash->{helper}{generatorV8LegacyNext};
    $hash->{helper}{generatorV8Next} = time+120;
    return undef;
}

sub MSwitch_Generator_Legacy_Route {
    my ($hash) = @_;
    # An imported config removes absorb mode via the native saveconfig function.
    if ($hash->{helper}{generatorV8Absorb} && ($hash->{helper}{mode}//'') eq 'absorb') {
        return 'wizard';
    }
    delete $hash->{helper}{generatorV8Absorb};
    my $request = delete $hash->{helper}{generatorV8LegacyNext};
    return '' unless ref($request) eq 'HASH' && $request->{until} >= time
        && MSwitch_Generator_Eligible($hash) && MSwitch_Generator_CanApply($hash);
    my $selection = $request->{selection};
    if ($selection eq 'wizard') {
        return '' unless MSwitch_Generator_IsBlank($hash);
        $hash->{helper}{generatorV8Absorb} = { exists=>exists($hash->{NOTIFYDEV}), value=>$hash->{NOTIFYDEV} };
        $hash->{helper}{mode} = 'absorb';
        $hash->{helper}{modesince} = time;
    }
    return $selection;
}


sub MSwitch_Generator_Embedded_Clear {
    my ($hash) = @_;
    my $session = delete $hash->{helper}{generatorV9Import};
    return unless ref($session) eq 'HASH';
    # Only restore the subscription if our own capture is still active.
    # Native saveconfig clears helper mode, so a saved configuration is never undone.
    if ($session->{capture} && ($hash->{helper}{mode}//'') eq 'absorb') {
        delete $hash->{helper}{mode};
        delete $hash->{helper}{modesince};
        if ($session->{notify_exists}) { $hash->{NOTIFYDEV} = $session->{notify_value}; }
        else { delete $hash->{NOTIFYDEV}; }
    }
    return;
}

sub MSwitch_Generator_Embedded_Expire {
    my ($hash,$token) = @_;
    my $session = $hash->{helper}{generatorV9Import};
    return unless ref($session) eq 'HASH' && defined($token) && $session->{token} eq $token;
    MSwitch_Generator_Embedded_Clear($hash) if $session->{until} <= time;
    return;
}

sub MSwitch_Generator_Embedded_Timer {
    my ($args) = @_;
    return unless ref($args) eq 'ARRAY';
    my ($name,$token) = @$args;
    return unless exists $defs{$name};
    MSwitch_Generator_Embedded_Expire($defs{$name},$token);
    return;
}

sub MSwitch_Generator_Embedded_Open {
    my ($hash,$choice,$confirm,$token,@rest) = @_;
    my $name = $hash->{NAME};
    return MSwitch_Generator_LocalizeError($name,'errGeneratorRequest') if @rest
        || !defined($choice) || $choice !~ /\A(?:at|notify|config|wizard)\z/
        || ($confirm//'') ne 'confirmed' || !defined($token) || $token !~ /\A[0-9a-f]{32}\z/;
    my $previous = $hash->{helper}{generatorV9Import};
    if (ref($previous) eq 'HASH') {
        MSwitch_Generator_Embedded_Expire($hash,$previous->{token});
        return MSwitch_Generator_LocalizeError($name,'errImportAlreadyOpen') if exists $hash->{helper}{generatorV9Import};
    }
    return MSwitch_Generator_LocalizeError($name,'errRestricted')
        unless MSwitch_Generator_Eligible($hash) && MSwitch_Generator_CanApply($hash);
    return MSwitch_Generator_LocalizeError($name,'errLegacyWizardBlank')
        if $choice eq 'wizard' && !MSwitch_Generator_IsBlank($hash);
    # Capture expires well before the destructive timeout of the old wizard.
    my $lifetime = $choice eq 'wizard' ? 600 : 1800;
    my $until = time + $lifetime;
    $hash->{helper}{generatorV9Import} = {token=>$token,selection=>$choice,until=>$until,started=>0};
    InternalTimer($until,'MSwitch_Generator_Embedded_Timer',[$name,$token],0);
    return undef;
}

sub MSwitch_Generator_Embedded_Route {
    my ($hash,$token) = @_;
    return '' unless defined($token) && $token =~ /\A[0-9a-f]{32}\z/;
    my $session = $hash->{helper}{generatorV9Import};
    return '' unless ref($session) eq 'HASH' && $session->{token} eq $token;
    MSwitch_Generator_Embedded_Expire($hash,$token);
    return '' unless exists $hash->{helper}{generatorV9Import};
    if (!$session->{started}) {
        if (!MSwitch_Generator_Eligible($hash) || !MSwitch_Generator_CanApply($hash)
            || ($session->{selection} eq 'wizard' && !MSwitch_Generator_IsBlank($hash))) {
            MSwitch_Generator_Embedded_Clear($hash);
            return '';
        }
        if ($session->{selection} eq 'wizard') {
            $session->{capture}=1;
            $session->{notify_exists}=exists $hash->{NOTIFYDEV};
            $session->{notify_value}=$hash->{NOTIFYDEV};
            $hash->{helper}{mode}='absorb';
            $hash->{helper}{modesince}=time;
        }
        $session->{started}=1;
    } elsif ($session->{capture} && ($hash->{helper}{mode}//'') ne 'absorb') {
        # Do not restart capture after the legacy saveconfig has finished.
        MSwitch_Generator_Embedded_Clear($hash); return '';
    }
    return $session->{selection};
}

sub MSwitch_Generator_Embedded_Apply {
    my ($hash,$token,$confirm,$payload,@rest) = @_;
    return 'errGeneratorRequest' if @rest || !defined($token) || ($confirm//'') ne 'confirmed'
        || !defined($payload) || length($payload)>400000 || $payload !~ /\A(?:[0-9a-fA-F]{2})+\z/;
    my $session=$hash->{helper}{generatorV9Import};
    return 'errImportSession' unless ref($session) eq 'HASH' && $session->{token} eq $token
        && $session->{started} && !$session->{applied};
    MSwitch_Generator_Embedded_Expire($hash,$token);
    return 'errImportSession' unless exists $hash->{helper}{generatorV9Import};
    if ($session->{capture}) {
        return 'errImportSession' unless ($hash->{helper}{mode}//'') eq 'absorb';
    } else {
        return 'errRestricted' unless MSwitch_Generator_Eligible($hash) && MSwitch_Generator_CanApply($hash);
    }
    # Prevent an empty/malformed upload from reaching the destructive native restore.
    # This is intentionally only a format check; the old import semantics are retained.
    my $raw=MSwitch_Asc($payload);
    return 'errImportFormat' unless $raw =~ /(?:^|\n)#S \.First_init -> done(?:\r?\n|$)/
        && $raw =~ /(?:^|\n)#S \.Device_Events -> / && $raw =~ /(?:^|\n)#S \.V_Check -> /;
    MSwitch_Make_Undo($hash);

    $session->{applied}=1; # prevent duplicate submissions even if the native importer reports no reply
    MSwitch_saveconf($hash,$payload);
    return undef;
}

sub MSwitch_Generator_Embedded_Close {
    my ($hash,$token,@rest) = @_;
    my $session = $hash->{helper}{generatorV9Import};
    return undef unless ref($session) eq 'HASH';
    return MSwitch_Generator_LocalizeError($hash->{NAME},'errGeneratorRequest')
        if @rest || !defined($token) || $token ne $session->{token};
    MSwitch_Generator_Embedded_Clear($hash);
    return undef;
}

sub MSwitch_Generator_Event_OK {
    my ($event) = @_;
    # First draft: one conventional reading:value event, no Perl/regex syntax.
    return defined($event) && !ref($event) && length($event) <= 180
        && $event =~ /\A[A-Za-z0-9_.-]+:[A-Za-z0-9_.+ -]+\z/;
}

sub MSwitch_Generator_Commands {
    my ($device) = @_;
    my %commands;
    return \%commands if !MSwitch_Generator_Name_OK($device) || !exists $defs{$device};
    # AbsCmd branch handling in the module uses name delimiters; avoid ambiguity.
    return \%commands if $device =~ /-/;
    my $setlist = getAllSets($device) // '';
    for my $item (split /\s+/, $setlist) {
        my ($cmd, $spec) = split /:/, $item, 2;
        next if !defined($cmd) || $cmd !~ /\A[A-Za-z0-9_][A-Za-z0-9_.-]{0,63}\z/;
        next if $cmd eq 'no_action' || $cmd =~ /MSwitchtoggle/;
        $spec = '' unless defined $spec;
        # Only conventional button, enum, numeric slider and simple text arguments.
        if ($spec eq '' || $spec eq 'noArg') {
            $commands{$cmd} = { kind => 'none' };
        } elsif ($spec =~ /\Aslider,(-?\d+(?:\.\d+)?),(\d+(?:\.\d+)?),(-?\d+(?:\.\d+)?)\z/) {
            my ($min,$step,$max) = ($1,$2,$3);
            next if $step <= 0 || $min > $max;
            $commands{$cmd} = { kind => 'slider', min => $min, step => $step, max => $max };
        } elsif ($spec =~ /\AtextField(?:-long)?\z/) {
            $commands{$cmd} = { kind => 'text' };
        } elsif ($spec =~ /\A[A-Za-z0-9_.+-]+(?:,[A-Za-z0-9_.+-]+)+\z/) {
            $commands{$cmd} = { kind => 'enum', options => [split /,/, $spec] };
        }
    }
    return \%commands;
}

sub MSwitch_Generator_Events {
    my ($source) = @_;
    my (%seen, %suggestions);
    # Reuse real events already recorded by the existing MSwitch event monitor.
    # No changes to NOTIFYDEV, event logging, or any device are necessary.
    for my $device (values %defs) {
        next unless ($device->{TYPE} // '') eq 'MSwitch';
        my $helper = $device->{helper} || {};
        my $eventstores = $helper->{events} || {};
        for my $key ($source, 'all_events') {
            my $events = $eventstores->{$key};
            next unless ref($events) eq 'HASH';
            for my $full (keys %$events) {
                next unless $full =~ /\A\Q$source\E:(.*)\z/;
                my $event = $1;
                $seen{$event} = 1 if MSwitch_Generator_Event_OK($event);
            }
        }
        my $log = $helper->{eventlog};
        if (ref($log) eq 'HASH') {
            for my $full (values %$log) {
                next unless defined($full) && $full =~ /\A\Q$source\E:(.*)\z/;
                my $event = $1;
                $seen{$event} = 1 if MSwitch_Generator_Event_OK($event);
            }
        }
    }
    # For unmonitored devices, offer current readings as explicitly labeled suggestions.
    my $readings = $defs{$source}{READINGS} || {};
    for my $reading (keys %$readings) {
        next if $reading =~ /^\./;
        my $value = $readings->{$reading}{VAL};
        next unless defined($value) && !ref($value);
        my $event = "$reading:$value";
        $suggestions{$event} = 1 if MSwitch_Generator_Event_OK($event) && !$seen{$event};
    }
    my @seen = sort keys %seen;
    my @suggestions = sort keys %suggestions;
    splice @seen, 150 if @seen > 150;
    splice @suggestions, 150 if @suggestions > 150;
    return { events => \@seen, readings => \@suggestions, readingNames => [sort grep {/\A[A-Za-z0-9_.-]{1,100}\z/ && !/^\./} keys %$readings] };
}

# Viewing/previewing is independent of the existing device configuration.
# Protect special system/legacy devices against replacement, and fingerprint
# only configuration fields (not dynamic readings) to reject stale previews.
sub MSwitch_Generator_CanApply {
    my ($hash) = @_;
    my $name = $hash->{NAME};
    return 0 if !MSwitch_Generator_Name_OK($name) || ($hash->{TYPE} // '') ne 'MSwitch';
    return 0 if ($hash->{helper}{mode} // '') ne '';
    return 0 if ReadingsVal($name, '.msconfig', '0') ne '0';
    return 0 if ReadingsVal($name, '.sysconf', '') ne '';
    return 0 if ReadingsVal($name, '.change', '') ne '';
    return 0 if ReadingsVal($name, '.lock', '0') !~ /\A(?:0|)\z/;
    return 0 if AttrVal($name, 'MSwitch_Modul_Mode', '0') ne '0';
    return 0 unless AttrVal($name, 'MSwitch_Mode', $startmode) =~ /\A(?:Notify|Full)\z/;
    return 1;
}

sub MSwitch_Generator_Fingerprint {
    my ($hash) = @_;
    require Digest::SHA;
    my $name = $hash->{NAME};
    my %snapshot;
    for my $key (keys %{$hash->{READINGS} || {}}) {
        next unless $key =~ /\A\.(?:Trigger_|Device_Affected|Distributor|sysconf|lock|change|msconfig)/;
        $snapshot{$key} = ReadingsVal($name, $key, '');
    }
    # Device attributes can change the meaning of trigger/action readings.
    $snapshot{attrs} = { %{$attr{$name} || {}} };
    return Digest::SHA::sha256_hex(JSON->new->ascii->canonical->encode(\%snapshot));
}

# Structured, beginner-safe builders for native MSwitch fields. No raw regex,
# Perl, free commands, or direct user-supplied expression strings are accepted.
sub MSwitch_Generator_Clock_OK {
    my ($time) = @_;
    return defined($time) && !ref($time) && $time =~ /\A(?:[01][0-9]|2[0-3]):[0-5][0-9]\z/;
}

sub MSwitch_Generator_Days {
    my ($days) = @_;
    return unless defined($days) && !ref($days);
    my %preset = (daily => '1,2,3,4,5,6,7', weekdays => '1,2,3,4,5', weekend => '6,7');
    $days = $preset{$days} if exists($preset{$days});
    return unless $days =~ /\A[1-7](?:,[1-7]){0,6}\z/;
    my %d = map { $_ => 1 } split /,/, $days;
    return join ',', sort keys %d;
}

sub MSwitch_Generator_Minutes {
    my ($clock) = @_;
    my ($h,$m) = split /:/, $clock;
    return $h*60+$m;
}

sub MSwitch_Generator_Trigger {
    my ($name,$input) = @_;
    return { error => 'errMissingTrigger' } unless ref($input) eq 'HASH';
    my ($kind,$source,$event,$clock,$days) = @{$input}{qw(kind source event clock days)};
    return { error => 'errTriggerType' }
        unless defined($kind) && !ref($kind) && $kind =~ /\A(?:event|time|both|manual)\z/;
    my $has_event = $kind eq 'event' || $kind eq 'both';
    my $has_time = $kind eq 'time' || $kind eq 'both';
    my ($trigger_device,$full_event,$pattern,$timespec) = ('no_trigger','no_trigger','no_trigger','');
    my ($reading,$match,$event_value,$daylist,$schedule_label,$schedule_type) = ('','','','','','');
    my @slots;
    if ($has_event) {
        return { error => 'errTriggerDevice' }
            if !MSwitch_Generator_Name_OK($source) || !exists $defs{$source} || $source eq $name;
        $match = $input->{match} // 'exact';
        return { error => 'errEventMatch' } if ref($match) || $match !~ /\A(?:exact|reading)\z/;
        if ($match eq 'reading') {
            $reading = $input->{reading};
            return { error => 'errReading' }
                unless defined($reading) && !ref($reading) && $reading =~ /\A[A-Za-z0-9_.-]{1,100}\z/
                    && exists $defs{$source}{READINGS}{$reading};
            $full_event = "$source:$reading";
            $pattern = "$source:$reading";
            $pattern =~ s/([.+])/\\$1/g;
            $pattern .= ':.*\z';
        } else {
            return { error => 'errEvent' } unless MSwitch_Generator_Event_OK($event);
            ($reading,$event_value) = split /:/,$event,2;
            $full_event = "$source:$event";
            $pattern = $full_event;
            $pattern =~ s/([.+])/\\$1/g;
            $pattern .= '\z';
        }
        $trigger_device=$source;
    }
    if ($has_time) {
        $daylist = MSwitch_Generator_Days($days);
        return { error => 'errDays' } unless defined($daylist);
        my $daypart = $daylist eq '1,2,3,4,5,6,7' ? '' : '|WDAY='.$daylist;
        my $schedule = $input->{schedule} // 'fixed';
        $schedule_type = $schedule unless ref($schedule);
        return { error => 'errSchedule' } if ref($schedule) || $schedule !~ /\A(?:fixed|interval|random)\z/;
        if ($schedule eq 'fixed') {
            my $clocks = exists($input->{clocks}) ? $input->{clocks} : [$clock];
            return { error => 'errTimesCount' } unless ref($clocks) eq 'ARRAY' && @$clocks >= 1 && @$clocks <= 3;
            my %seen;
            for my $c (@$clocks) {
                return { error => 'errTime' }
                    unless MSwitch_Generator_Clock_OK($c) && $c ne '00:00';
                return { error => 'errDuplicateTime' } if $seen{$c}++;
                push @slots, MSwitch_Generator_Minutes($c);
            }
            $timespec = join '[NEXTTIMER]', map { 'TIME='.$_.$daypart } @$clocks;
            $schedule_label = join ', ', @$clocks;
        } else {
            my ($from,$to) = @{$input}{qw(from to)};
            return { error => 'errTimeWindow' }
                unless MSwitch_Generator_Clock_OK($from) && MSwitch_Generator_Clock_OK($to) && $from ne '00:00' && $from lt $to;
            my ($first,$last)=map { MSwitch_Generator_Minutes($_) } ($from,$to);
            if ($schedule eq 'interval') {
                my $interval=$input->{interval};
                return { error => 'errInterval' }
                    unless defined($interval) && !ref($interval) && $interval =~ /\A\d{1,3}\z/ && $interval >= 5 && $interval <= 240;
                for(my $m=$first;$m<$last;$m+=$interval){push @slots,$m;}
                $timespec=sprintf('REPEAT=%02d:%02d*%s-%s',int($interval/60),$interval%60,$from,$to).$daypart;
                $schedule_label="$from-$to / $interval";
            } else {
                # Conservative conflict check: any minute inside the random range.
                @slots=($first..$last);
                $timespec="RANDOM=$from-$to".$daypart;
                $schedule_label="$from-$to";
            }
        }
    }
    return {kind=>$kind,source=>$trigger_device,event=>$full_event,reading=>$reading,match=>$match,
        value=>$event_value,pattern=>$pattern,time=>$timespec,
        eventLabel=>($has_event?$full_event:''),scheduleLabel=>$schedule_label,scheduleType=>$schedule_type,
        days=>($has_time?$daylist:''),slots=>\@slots};
}

sub MSwitch_Generator_Window {
    my ($from,$to) = @_;
    return ('','') if (!defined($from) || (!ref($from) && $from eq '')) && (!defined($to) || (!ref($to) && $to eq ''));
    return ('','errWindow') unless MSwitch_Generator_Clock_OK($from) && MSwitch_Generator_Clock_OK($to) && $from ne $to;
    return ("[$from-$to]",'');
}

sub MSwitch_Generator_Action {
    my ($name,$input) = @_;
    return { error => 'errMissingAction' } unless ref($input) eq 'HASH';
    my ($target,$cmd,$arg)=@{$input}{qw(target cmd arg)};
    return { error => 'errTarget' }
        if !MSwitch_Generator_Name_OK($target) || !exists $defs{$target}
            || $target eq $name;
    return { error => 'errCommand' } if !defined($cmd) || ref($cmd);
    my $commands = MSwitch_Generator_Commands($target);
    return { error => 'errUnavailableCommand' } if !exists $commands->{$cmd};
    my $spec = $commands->{$cmd};
    $arg = '' unless defined($arg);
    return { error => 'errArgument' }
        if ref($arg) || length($arg) > 100 || $arg !~ /\A[A-Za-z0-9_.+ -]*\z/;
    if ($spec->{kind} eq 'none') {
        return { error => 'errNoArgument' } if $arg ne '';
    } elsif ($spec->{kind} eq 'enum') {
        return { error => 'errChooseArgument' } if !grep { $_ eq $arg } @{$spec->{options}};
    } elsif ($spec->{kind} eq 'slider') {
        return { error => 'errNumericArgument' }
            if $arg !~ /\A-?\d+(?:\.\d+)?\z/ || $arg < $spec->{min} || $arg > $spec->{max};
        my $steps = ($arg - $spec->{min}) / $spec->{step};
        return { error => 'errSliderStep' }
            if abs($steps - int($steps + 0.5)) > 0.00001;
    } elsif ($arg eq '') {
        return { error => 'errEnterArgument' };
    }
    my $delay = $input->{delay} // 0;
    return { error => 'errDelay' }
        unless !ref($delay) && $delay =~ /\A\d{1,5}\z/ && $delay <= 86400;
    my $check = $input->{check} // 'before';
    my %checks=(before=>'delay0',both=>'delay1',after=>'delay2');
    return { error => 'errDelayCheck' } if ref($check) || !exists $checks{$check};
    my $repeat=$input->{repeat} // 0;
    return { error => 'errRepeatCount' }
        unless !ref($repeat) && $repeat =~ /\A[0-5]\z/;
    my $interval=$input->{repeatInterval} // 10;
    return { error => 'errRepeatInterval' }
        if $repeat && (ref($interval) || $interval !~ /\A\d{1,4}\z/ || $interval<10 || $interval>3600);
    $interval=0 unless $repeat;
    my $repeatcheck=$input->{repeatCheck} // '0';
    return { error => 'errRepeatCheck' } if ref($repeatcheck) || $repeatcheck !~ /\A[01]\z/;
    my $stop=$input->{stop} // '0';
    return { error => 'errStop' } if ref($stop) || $stop !~ /\A[01]\z/;
    # A conditional stop or repeat is an expert-mode feature. Delayed repeat
    # semantics vary by branch; keep this draft's repeated actions immediate.
    return { error => 'errRepeatDelay' } if $repeat && $delay;
    return { error => 'errStopDelayRepeat' } if $stop && ($delay || $repeat);
    my @conditions;
    my ($window,$window_error)=MSwitch_Generator_Window(@{$input}{qw(windowFrom windowTo)});
    return {error=>$window_error} if $window_error ne '';
    push @conditions,$window if $window ne '';
    my $condition=$input->{condition};
    if (defined($condition)) {
        return {error=>'errReadingCondition'} unless ref($condition) eq 'HASH';
        my ($dev,$reading,$op,$value)=@{$condition}{qw(device reading op value)};
        return {error=>'errConditionDevice'}
            unless MSwitch_Generator_Name_OK($dev) && exists($defs{$dev}) && defined($reading) && !ref($reading)
                && $dev =~ /\A[A-Za-z0-9_.]{1,50}\z/ && $reading =~ /\A[A-Za-z0-9_.]{1,50}\z/
                && exists($defs{$dev}{READINGS}{$reading});
        return {error=>'errComparison'} unless defined($op) && !ref($op) && $op =~ /\A(?:eq|ne|==|!=|<|<=|>|>=)\z/;
        return {error=>'errComparisonValue'} unless defined($value) && !ref($value) && length($value)<=80;
        if ($op eq 'eq' || $op eq 'ne') {
            return {error=>'errTextComparison'} unless $value =~ /\A[A-Za-z0-9_.+ -]+\z/;
            push @conditions, "[$dev:$reading] ne \"undef\"", "[$dev:$reading] $op \"$value\"";
        } else {
            return {error=>'errNumericComparison'} unless $value =~ /\A-?\d{1,8}(?:\.\d{1,6})?\z/;
            # The native :d suffix reads the numeric part of a reading.
            push @conditions, "[$dev:$reading:d] ne \"undef\"", "[$dev:$reading:d] $op $value";
        }
    }
    my $cond=join ' AND ',@conditions;
    my $label="set $target $cmd".($arg ne ''?" $arg":'');
    return {target=>$target,cmd=>$cmd,arg=>$arg,delay=>0+$delay,
        delayMode=>$checks{$check},condition=>$cond,repeat=>0+$repeat,interval=>0+$interval,
        repeatCheck=>($repeat?$repeatcheck:'0'),stop=>$stop,
        action=>$label, expert=>($repeat||$stop?1:0)};
}

sub MSwitch_Generator_Preview {
    my ($hash,$payload)=@_;
    return {error=>'errDevice'} unless ref($hash) eq 'HASH' && ($hash->{TYPE}//'') eq 'MSwitch';
    return {error=>'errRequest'} if !defined($payload) || length($payload)>16000 || $payload !~ /\A(?:[0-9a-fA-F]{2})+\z/;
    my $input=eval { JSON->new->decode(pack('H*',$payload)) };
    return {error=>'errRequest'} if $@ || ref($input) ne 'HASH';
    my ($name,$mode,$branches)=@{$input}{qw(name mode branches)};
    return {error=>'errName'} unless MSwitch_Generator_Name_OK($name) && $name eq $hash->{NAME};
    return {error=>'errMode'} unless defined($mode) && !ref($mode) && $mode =~ /\A(?:Full|Notify|Dummy)\z/;
    if ($mode eq 'Dummy') {
        return {error=>'errRequest'} unless ref($branches) eq 'ARRAY' && !@$branches;
        return {name=>$name,mode=>$mode,branches=>[],expert=>0,
            canApply=>MSwitch_Generator_CanApply($hash)?1:0,fingerprint=>MSwitch_Generator_Fingerprint($hash),
            config=>{
                '.Trigger_device'=>'no_trigger','.Trigger_Whitelist'=>'',
                (map { $_=>'no_trigger' } qw(.Trigger_on .Trigger_off .Trigger_cmd_on .Trigger_cmd_off)),
                (map { ('.Trigger_time_'.$_)=>'' } 1..5),
                '.Trigger_condition'=>'','.Distributor'=>'','.Device_Events'=>'no_trigger',
                '.Device_Affected'=>'no_device','.Device_Affected_Details_new'=>'no_device',
                '.Trigger_log'=>'off','.First_init'=>'done','.V_Check'=>$vupdate
            }};
    }
    return {error=>'errBothBranches'} unless ref($branches) eq 'ARRAY' && @$branches==2;
    my (@pairs,@actions);
    my $expert=0;
    for my $i (0,1) {
        my $b=$branches->[$i];
        my $p=MSwitch_Generator_Trigger($name,$b);
        return {error=>'CMD'.($i+1).': '.$p->{error}} if $p->{error};
        push @pairs,$p;
        my $list=exists($b->{actions})?$b->{actions}:[$b]; # older open browser page
        return {error=>'errActionCount'} unless ref($list) eq 'ARRAY' && @$list>=1 && @$list<=3;
        my @row;
        for my $j (0..$#$list) {
            my $a=MSwitch_Generator_Action($name,$list->[$j]);
            return {error=>'CMD'.($i+1).' / '.($j+1).': '.$a->{error}} if $a->{error};
            $expert ||= $a->{expert};
            push @row,$a;
        }
        push @actions,\@row;
    }
    my ($one,$two)=@pairs;
    my %sources=map { $_->{source} => 1 } grep { $_->{source} ne 'no_trigger' } @pairs;
    my @sources=sort keys %sources;
    # Native all_events + a *nonempty* exact NOTIFYDEV whitelist subscribes to
    # only these two FHEM devices, never to the entire event bus.
    my $source=@sources>1?'all_events':@sources?$sources[0]:'no_trigger';
    my $whitelist=@sources>1?join(',',@sources):'';
    for my $list (@actions) {
        return {error=>'errFeedback'} if grep { $sources{$_->{target}} } @$list;
    }
    return {error=>'errEventOverlap'}
        if $one->{source} ne 'no_trigger' && $one->{source} eq $two->{source} && $one->{reading} eq $two->{reading}
        && ($one->{match} eq 'reading' || $two->{match} eq 'reading' || $one->{value} eq $two->{value});
    if ($one->{days} ne '' && $two->{days} ne '') {
        my %days=map { $_=>1 } split /,/,$one->{days};
        if (grep { $days{$_} } split /,/,$two->{days}) {
            my %minutes=map { $_=>1 } @{$one->{slots}};
            return {error=>'errTimeOverlap'} if grep { $minutes{$_} } @{$two->{slots}};
        }
    }
    my (@affected,@details,%rowcount);
    my $priority=0;
    # Combine the common beginner on/off pair into one native row. Multiple
    # actions or expert options use independent rows with unique indices.
    my $merge=@{$actions[0]}==1 && @{$actions[1]}==1
        && $actions[0][0]{target} eq $actions[1][0]{target}
        && !$actions[0][0]{expert} && !$actions[1][0]{expert};
    my @rows;
    if($merge){push @rows,[$actions[0][0],$actions[1][0]];}
    else {
        for my $i (0,1) {
            for my $a (@{$actions[$i]}) {
                push @rows,$i==0?[$a,undef]:[undef,$a];
            }
        }
    }
    for my $r (@rows) {
        my ($a,$b)=@$r;
        my $active=$a||$b;
        my $target=$active->{target};
        my $row=$target.'-AbsCmd'.(++$rowcount{$target});
        ++$priority;
        push @affected,$row;
        my @d=map { defined($_)?sprintf('%02d:%02d:%02d',int($_->{delay}/3600),int($_->{delay}/60)%60,$_->{delay}%60):'00:00:00' } ($a,$b);
        push @details,join '#[NF]',$row,
            ($a?$a->{cmd}:'no_action'),($b?$b->{cmd}:'no_action'),
            ($a?$a->{arg}:''),($b?$b->{arg}:''),
            ($a?$a->{delayMode}:'delay0'),($b?$b->{delayMode}:'delay0'),@d,
            ($a?$a->{condition}:''),($b?$b->{condition}:''),
            $active->{repeat},$active->{interval},$priority,'0','',
            ($a?$a->{stop}:'0'),($b?$b->{stop}:'0'),'1','0',$active->{repeatCheck},'','';
    }
    my @events=map { $_->{pattern} } grep { $_->{source} ne 'no_trigger' } @pairs;
    my @review;
    for my $i (0,1) {
        my $p=$pairs[$i];
        push @review,{kind=>$p->{kind},event=>$p->{eventLabel},eventAny=>($p->{match} eq "reading" ? 1 : 0),schedule=>$p->{scheduleLabel},scheduleType=>$p->{scheduleType},days=>$p->{days},
            trigger=>($p->{eventLabel}||$p->{scheduleLabel}),action=>$actions[$i][0]{action},
            actions=>[map {+{action=>$_->{action},delay=>$_->{delay},condition=>$_->{condition},repeat=>$_->{repeat},
              repeatInterval=>$_->{interval},check=>$_->{delayMode},repeatCheck=>$_->{repeatCheck},stop=>$_->{stop}}} @{$actions[$i]}]};
    }
    return {name=>$name,mode=>$mode,branches=>\@review,expert=>$expert?1:0,
        canApply=>MSwitch_Generator_CanApply($hash)?1:0,fingerprint=>MSwitch_Generator_Fingerprint($hash),
        config=>{
          '.Trigger_device'=>$source,'.Trigger_Whitelist'=>$whitelist,
          '.Trigger_on'=>($mode eq 'Full'?$one->{pattern}:'no_trigger'),
          '.Trigger_off'=>($mode eq 'Full'?$two->{pattern}:'no_trigger'),
          '.Trigger_cmd_on'=>($mode eq 'Notify'?$one->{pattern}:'no_trigger'),
          '.Trigger_cmd_off'=>($mode eq 'Notify'?$two->{pattern}:'no_trigger'),
          '.Trigger_time_1'=>($mode eq 'Full'?$one->{time}:''),
          '.Trigger_time_2'=>($mode eq 'Full'?$two->{time}:''),
          '.Trigger_time_3'=>($mode eq 'Notify'?$one->{time}:''),
          '.Trigger_time_4'=>($mode eq 'Notify'?$two->{time}:''),
          '.Trigger_time_5'=>'','.Trigger_condition'=>'',
          '.Distributor'=>'','.Device_Events'=>(@events?join('#[tr]',@events):'no_trigger'),
          '.Device_Affected'=>join(',',@affected),'.Device_Affected_Details_new'=>MSwitch_Hex(join('#[ND]',@details)),
          '.Trigger_log'=>'off','.First_init'=>'done','.V_Check'=>$vupdate
        }};
}

sub MSwitch_Generator_Apply {
    my ($hash, $payload, $fingerprint, $confirm) = @_;
    return 'errConfirmation' unless defined($confirm) && $confirm eq 'confirmed';
    return 'errPreview' unless defined($fingerprint) && $fingerprint =~ /\A[a-f0-9]{64}\z/;
    my $plan = MSwitch_Generator_Preview($hash, $payload);
    return $plan->{error} if exists $plan->{error};
    return 'errRestricted' unless $plan->{canApply};
    return 'errStale'
        unless $fingerprint eq $plan->{fingerprint};
    my $name = $hash->{NAME};
    # Validate immediately before writing, and disable first, using FHEM's
    # normal attribute path. No commands are sent to the action target here.
    MSwitch_Make_Undo($hash);

    if (AttrVal($name, 'disable', '0') ne '1') {
        my $error = AnalyzeCommandChain($hash->{CL}, "attr $name disable 1");
        return $error if defined($error) && $error ne '';
        return 'errDisable' if AttrVal($name, 'disable', '0') ne '1';
    }
    my $config = $plan->{config};
    if (AttrVal($name, 'MSwitch_Mode', $startmode) ne $plan->{mode}) {
        my $error = AnalyzeCommandChain($hash->{CL}, "attr $name MSwitch_Mode ".$plan->{mode});
        return $error if defined($error) && $error ne '';
        return 'errChangeMode' if AttrVal($name, 'MSwitch_Mode', $startmode) ne $plan->{mode};
    }
    # The assistant creates a passive Dummy, without self-triggered actions.
    if ($plan->{mode} eq 'Dummy' && AttrVal($name,'MSwitch_Selftrigger_always','0') ne '0') {
        my $error=AnalyzeCommandChain($hash->{CL}, "attr $name MSwitch_Selftrigger_always 0");
        return $error if defined($error) && $error ne '';
        return 'errChangeMode' if AttrVal($name,'MSwitch_Selftrigger_always','0') ne '0';
    }
    # Repeats and conditional stop use native expert features; leave an
    # existing expert setting alone otherwise.
    if ($plan->{expert} && AttrVal($name,'MSwitch_Expert','0') ne '1') {
        my $error=AnalyzeCommandChain($hash->{CL}, "attr $name MSwitch_Expert 1");
        return $error if defined($error) && $error ne '';
        return 'errExpert' if AttrVal($name,'MSwitch_Expert','0') ne '1';
    }
    # Native disable and mode callbacks may modify timers or NOTIFYDEV.
    # Clear delayed commands, repeats and timers before storing the new setup.
    MSwitch_Delete_Delay($hash, 'all');
    MSwitch_DeleteRepeats($hash);
    MSwitch_Clear_timer($hash);
    $hash->{NOTIFYDEV} = 'no_trigger';
    readingsBeginUpdate($hash);
    for my $key (sort keys %$config) {
        readingsBulkUpdate($hash, $key, $config->{$key}, 0);
    }
    readingsBulkUpdate($hash, "state", ($plan->{mode} eq 'Notify' ? 'active' : 'off'), 0);
    readingsEndUpdate($hash, 0);
    delete $data{MSwitch}{$name}{Device_Affected_Details};
    delete $data{MSwitch}{$name}{TCond};
    delete $hash->{helper}{config};
    delete $hash->{helper}{eventtoid};
    delete $hash->{helper}{events};
    delete $hash->{READINGS}{'.Device_Affected_Details'}; # old data structure, if present
    MSwitch_assoziation($hash);
    # Activation via disable=0 uses the existing AttrFn to set NOTIFYDEV
    # and build the native timers. Until then no new timer is scheduled.
    if ($plan->{mode} eq 'Dummy') { delete $hash->{MSwitch_Eventsave}; }
    else { $hash->{MSwitch_Eventsave} = 'unsaved'; }
    return;
}

sub MSwitch_Generator_Get {
    my ($hash, $opt, @args) = @_;
    my $result;
    if ($opt eq 'generatorDevices') {
        $result = { devices => [sort grep { MSwitch_Generator_Name_OK($_) && $_ ne $hash->{NAME} } keys %defs],
            mode => AttrVal($hash->{NAME}, 'MSwitch_Mode', $startmode) };
    } elsif ($opt eq 'generatorEvents' || $opt eq 'generatorCommands') {
        my $device = $args[0];
        $result = { error => 'errNotFound' };
        if (MSwitch_Generator_Name_OK($device) && exists($defs{$device})) {
            $result = $opt eq 'generatorEvents' ? MSwitch_Generator_Events($device)
                : { commands => MSwitch_Generator_Commands($device) };
        }
    } elsif ($opt eq 'generatorPreview') {
        $result = MSwitch_Generator_Preview($hash, $args[0]);
        delete $result->{config};
    } else {
        $result = { error => 'errUnknownRequest' };
    }
    if (exists $result->{error}) {
        my $message = MSwitch_Generator_LocalizeError($hash->{NAME}, $result->{error});
        require Encode;
        $result->{error} = utf8::is_utf8($message) ? $message : Encode::decode('UTF-8',$message);
    }
    return JSON->new->ascii->canonical->encode($result);
}

sub MSwitch_Generator_TrimLegacyImports {
    my ($hash) = @_;
    # The old Wizard uses absorb mode; check eligibility AFTER leaving that mode,
    # without mutating the device. Special devices retain their fallback.
    my %candidate = %$hash;
    $candidate{helper} = { %{$hash->{helper} || {}} };
    delete $candidate{helper}{mode} if ($candidate{helper}{mode}//'') eq 'absorb';
    return MSwitch_Generator_Eligible(\%candidate) && MSwitch_Generator_CanApply(\%candidate);
}

sub MSwitch_Generator_Legacy_Import_Menu {
    my ($trim) = @_;
    my $return = "<div id='mode'>Konfigurationsmodus:&nbsp;";
    if ($trim) {
        # start1, conf and starttemplate still dereference these IDs. No import action here.
        $return .= q{<span id="config" hidden style="display:none!important"></span><span id="importat" hidden style="display:none!important"></span><span id="importnotify" hidden style="display:none!important"></span>};
    } else {
        $return .=
"<input name=\"conf\" id=\"config\" type=\"button\" value=\"import MSwitch_Config\" onclick=\"javascript: conf('importCONFIG',id)\"\">&nbsp;
	<input name=\"conf\" id=\"importat\" type=\"button\" value=\"import AT\" onclick=\"javascript: conf('importAT',id)\"\">&nbsp;
	<input name=\"conf\" id=\"importnotify\" type=\"button\" value=\"import NOTIFY\" onclick=\"javascript: conf('importNOTIFY',id)\"\">
";
    }

    return $return;
}

sub MSwitch_Generator_Legacy_Import_Sources {
    my ($want_at,$want_notify,$strict) = @_;
    my (@ats,@notifies);
    if ($want_at) {
        for my $name (devspec2array("TYPE=at")) {
            next if $strict && !MSwitch_Generator_Name_OK($name);
            my $athash = $defs{$name};
            my $definition = $athash->{DEF} // '';
            next if $strict && $definition eq '';
            my $flag = substr($definition,0,1);
            if ($flag ne "+") {
                next if ($athash->{PERIODIC}//($strict?'no':'')) eq 'no';
                next if ($athash->{RELATIVE}//'no') eq 'yes';
            }
            push @ats, "'" . $name . "'";
        }
    }
    if ($want_notify) {
        for my $name (devspec2array("TYPE=notify")) {
            next if $strict && !MSwitch_Generator_Name_OK($name);
            push @notifies, "'" . $name . "'";
        }
    }
    return ('[' . join(',',@ats) . ']', '[' . join(',',@notifies) . ']');
}

sub MSwitch_Generator_Legacy_Panel {

    my ( $FW_wname, $d, $room, $pageHash, $selection ) =
      @_;    # pageHash is set for summaryFn.
    my $hash = $defs{$d};
    my $Name = $hash->{NAME};
    my @found_devices;
    # Unlike the old renderer, imports do not suspend the configured device.
    if ($selection eq 'wizard') {
        $hash->{NOTIFYDEV} = 'no_trigger';
        readingsSingleUpdate($hash,'EVENTCONF','start',0);
    }

    my $devstring;
    my $cmds;
    $cmds .=
"' reset_Switching_once loadHTTP timer:on,off del_repeats reset_device active del_function_data del_history_data:noArg inactive on off del_delays backup_MSwitch fakeevent exec_cmd_1 exec_cmd_2 wait del_repeats reload_timer change_renamed reset_status_counter:noArg reset_cmd_count ',";
    $devstring .= "'MSwitch_Self',";
    @found_devices = $selection eq 'wizard' ? devspec2array("TYPE=.*") : ();

    for (@found_devices) {
        next unless MSwitch_Generator_Name_OK($_);
        my $test = getAllSets($_) // '';
        if ( $test =~ m/.*'.*/ ) {
            MSwitch_LOG( $Name, 1,
"der Fhembefehl 'getAllSets' verursacht eine ungültige Rückgabe des Devices $_ , bitte den Modulautor informieren . Hierfür bitte den Devicetypen des Devices $_ angeben. "
            );
            $test =~ s/'//g;
        }
        $cmds      .= MSwitch_UI_Text_JSON($test) . ",";
        $devstring .= MSwitch_UI_Text_JSON($_) . ",";
    }

    chop $devstring;
    chop $cmds;
    $cmds =~ s/\n//g;
    $cmds =~ s/\r//g;
    $devstring = "[" . $devstring . "]";
    $cmds      = "[" . $cmds . "]";
    my $fileend = "x" . rand(1000);
    my $trim_imports = $selection eq 'wizard' && MSwitch_Generator_TrimLegacyImports($hash);
    my $legacy_imports = $selection eq 'wizard' && !$trim_imports;
    my ($at,$notify) = MSwitch_Generator_Legacy_Import_Sources(
        $selection eq 'at' || $legacy_imports,
        $selection eq 'notify' || $legacy_imports,1);
    my $return = MSwitch_Generator_Legacy_Import_Menu($trim_imports);

    my $template = "";
    if ($selection eq 'wizard') {
        my $param = MSwitch_HttpParams($hash, $templatefile . "01_inhalt.txt");
        my ($err,$templateinhalt) = HttpUtils_BlockingGet($param);
        for my $line (split /\n/, ($err ? '' : ($templateinhalt // ''))) {
            my ($key) = split /\|/, $line;
            next unless defined($key);
            my ($plainkey) = split /\./, $key;
            next unless defined($plainkey) && $plainkey =~ /\A[A-Za-z0-9_-]+\z/;
            $template .= '<option value="'.$plainkey.'">'.$plainkey.'</option>';
        }
        for my $file (<./FHEM/MSwitch/*.txt>) {
            next unless $file =~ m{/([A-Za-z0-9_-]+)\.txt$};
            $template .= '<option value="local/'.$1.'">local / '.$1.'</option>';
        }
    }

    $return .=
"<input name=\"template\" id=\"importTEMPLATE\" type=\"button\" value=\"import Template\" onclick=\"javascript: loadtemplate()\"\">";
    $return .=
        "<select id =\"templatefile\"  name=\"\"  >"
      . "<option value=\"empty_template\">empty_template</option>"
      . $template
      . "</select>";

    $return .= "
	</div>
	<br><br>
	<div id='speicherbank' style='display: none;'>
	<hr>Hilfselder ( werden unsichtbar )<br>
	Speicherbank1 bank 1-4: 
	<input id='bank1' type='text' value=''>
	<input id='bank2' type='text' value=''>
	<input id='bank3' type='text' value=''>
	<input id='bank4' type='text' value=''>
	</div>

	<div id='speicherbank1' style='display: none;'>
	Speicherbank2 bank 5-8: 
	<textarea id='bank5'></textarea>
	<textarea id='bank6'></textarea>
	<textarea id='bank7'></textarea>
	<textarea id='bank8'></textarea>
	</div>
	<div id='speicherbank2' style='display: none;'>
	Speicherbank2 bank 9-12: 
	<textarea id='bank9'></textarea>
	<textarea id='bank10'></textarea>
	<textarea id='bank11'></textarea>
	<textarea id='bank12'></textarea>
	<br>&nbsp;<hr>
	</div>
	<table border='0'>
	<tr>
	<td id='help'>Hilfetext</td>
	<td id='help1'></td>
	</tr>
	</table>";

    $return .=
"<input type=\"button\" id = \"showtemplate\" value=\"zeige Template\" onclick=\"javascript: toggletemplate()\" style=\"display:none\">";
    $return .= "<br>&nbsp;<br>";
    $return .= "<div id='empty' style=\"display:none\">";
    $return .= "Template: ";
    $return .=
"<input type=\"text\" id = \"templatename\" value=\"\"  style=\"background-color:transparent\">";
    $return .=
"&nbsp;<input type=\"button\" id = \"savetemplata\" value=\"Template lokal speichern\"  style=\"\" onclick=\"javascript: savetemplate()\">";
    $return .=
"&nbsp;<input type=\"button\" id = \"\" value=\"FreeCmd kodieren\"  style=\"\" onclick=\"javascript: showkode()\">";

    $return .=
"&nbsp;<input type=\"button\" id = \"\" value=\"Hilfe\"  style=\"\" onclick=\"javascript: alert(\'Verfügbar ab V5.31\')\">";

    $return .= "<br>&nbsp;<br>";
    $return .= "<div id='decode' style=\"display:none\">";
    $return .=
"<textarea id='decode1' style='width: 100%; height: 100px'>### insert code ###</textarea>";
    $return .=
"<br><input type=\"button\" id = \"\" value=\"kodieren\"  style=\"\" onclick=\"javascript: decode()\">";
    $return .=
"&nbsp;<input type=\"button\" id = \"\" value=\"dekodieren\"  style=\"\" onclick=\"javascript: encode()\">";
    $return .= "<br>&nbsp;</div>";
    $return .=
"<textarea id='emptyarea' style='width: 100%; height: 300px'>### insert template ###</textarea><br>
	 <input type=\"button\" id = \"execbutton\" value=\"Template ausführen\" onclick=\"javascript: execempty()\">
	 <br>&nbsp;<br>
	 </div>";
    $return .= "<div id='importWIZARD' style=\"display:none\">
	<table border = ''>
	<tr>
	<td id='monitor' style=\"text-align: center; vertical-align: middle;\">
	<br><select disabled=\"disabled\" style=\"width: 50em;\" size=\"15\" id =\"eventcontrol\" multiple=\"multiple\"></select>
	<br>&nbsp;<br>
	</td>
	</tr>
	<tr>
	<td style=\"text-align: center; vertical-align: middle;\">
	<br>&nbsp;<br>
	<input name=\"saveconf\" id=\"saveconf\" type=\"button\" disabled=\"disabled\" value=\"save new config\" onclick=\"javascript: saveconfig('rawconfig','wizard')\"\">
	</td>
	</tr>
	<tr>
	<td style=\"display:none; text-align: center; vertical-align: middle;\">	
	<textarea disabled id='rawconfig' style='width: 600px; height: 400px'></textarea>
	
	</td>
	</tr>
	</table>
	</div>";
    $return .= "
	<div id='importAT' style='display:none'></div>
	<div id='importNOTIFY' style='display:none'></div>
	<div id='importCONFIG' style='display:none'></div>
	<div id='importTemplate'>importTemplate</div>
	";

    my $ownattr = getAllAttr($Name);
    my @owna    = split( / /, ($ownattr // '') );
    my $j1      = "
	<script type=\"text/javascript\">
	";
    $j1 .= "// VARS
	const ownattr = [];
	const INQ = [];
	const templateinfo= [];
	";
    for my $akt (@owna) {

        next if !defined $akt;
        next if $akt eq "";
        my @test = split( /:/, $akt );

        if ( !defined $test[1] ) { next; }
        $j1 .= "ownattr[" . MSwitch_UI_Text_JSON($test[0]) . "] = " . MSwitch_UI_Text_JSON($test[1]) . ";\n";
    }

    my $vupdatedigit = substr( $vupdate, 1, length($vupdate) - 1 );
    $j1 .= "// firstconfig
	var logging ='off';
	var devices = " . $devstring . ";
	var cmds = " . $cmds . ";
	var i;
	var templatefile='" . $templatefile . "';
	var len = devices.length;
	var o = new Object();
	var devicename= '" . $Name . "';
	var mVersion= '" . $version . "';
	var MSDATAVERSION = '" . $vupdate . "';
	var MSDATAVERSIONDIGIT = " . $vupdatedigit . ";
	var notify = " . $notify . ";
	var at = " . $at . ";";

    $j1 .= "var templatesel ='no';";

    $j1 .= "\$(document).ready(function() {
    \$(window).load(function() {
	name = '$Name';
    loadScript(\"pgm2/MSwitch_Wizard.js?v=" . $fileend
      . "\", function(){start1(name)});";

    $j1 .= "return;
	}); 
	});
	</script>";

    $return .= $j1;
    return $return;
}

sub MSwitch_Generator_Legacy_Page {
    my ($wname,$device,$room,$pageHash,$selection,$language) = @_;
    my $texts = MSwitch_UI_WizardTexts($language);
    my $title = MSwitch_Modern_Escape($texts->{title});
    my $label = MSwitch_Modern_Escape($texts->{ 'import'.ucfirst($selection) });
    my $back = MSwitch_Modern_Escape($texts->{returnAssistant});
    my $hint = MSwitch_Modern_Escape($texts->{legacyPageHint});
    my $json = MSwitch_UI_Text_JSON($texts);
    my $panel = MSwitch_Generator_Legacy_Panel($wname,$device,$room,$pageHash,$selection);
    my $html = "<style>#msw-import-card{padding:14px;border:1px solid currentColor;border-radius:10px;overflow-x:auto}#msw-import-card textarea,#msw-import-card select{max-width:100%;box-sizing:border-box}#msw-import-card #mode{max-width:100%}#msw-import-card:not([data-selection='wizard']) #mode{display:none!important}</style>";
    $html .= "<div id='msw-import-card' data-selection='$selection' data-device='$device'><h2>$title &middot; $label</h2><p>$hint</p><p><button type='button' id='msw-import-back'>$back</button></p>";
    $html .= ($panel // '') . '</div>';
    $html .= <<'MSW_IMPORT_SCRIPT';
<script>
(function(){
 var root=document.getElementById('msw-import-card');if(!root)return;
 var owner=root.dataset.device, choice=root.dataset.selection, T=MSW_IMPORT_TEXTS;
 root.querySelector('#msw-import-back').onclick=function(){
   FW_cmd(FW_root+'?cmd='+encodeURIComponent('get '+owner+' generatorLegacyCancel')+'&XHR=1',function(){window.location.href=FW_root+'?detail='+encodeURIComponent(owner);});
 };
 // The old engine is loaded by its own callback. No new legacy JS on normal detail pages.
 var attempts=0, timer=setInterval(function(){
   var mode=root.querySelector('#mode');
   if(typeof window.conf!=='function'||!mode||mode.textContent.indexOf('Wizard Version:')===-1){
     if(++attempts>200)clearInterval(timer);return;
   }
   clearInterval(timer);
   // Every save through this entry point is explicitly confirmed. The old engine itself remains unchanged.
   if(typeof window.saveconfig==='function'){
     var original=window.saveconfig;
     window.saveconfig=function(){if(window.confirm(T.legacySaveConfirm))return original.apply(this,arguments);};
   }
   var choices={at:['importAT','importat'],notify:['importNOTIFY','importnotify'],config:['importCONFIG','config']};
   if(choices[choice])window.conf(choices[choice][0],choices[choice][1]);
 },100);
})();
</script>
MSW_IMPORT_SCRIPT
    $html =~ s/MSW_IMPORT_TEXTS/$json/;
    return $html;
}


sub MSwitch_Generator_Embedded_Page {
    my ($wname,$device,$room,$pageHash,$selection,$language,$token) = @_;
    my $texts = MSwitch_UI_WizardTexts($language);
    my $label = MSwitch_Modern_Escape($texts->{'import'.ucfirst($selection)});
    my $hint_text = $texts->{legacyPageHint};
    $hint_text .= ' ' . $texts->{modernImportApplyNotice} if $selection eq 'wizard';
    my $hint = MSwitch_Modern_Escape($hint_text);
    my $json = MSwitch_UI_Text_JSON($texts);
    my $panel = MSwitch_Generator_Legacy_Panel($wname,$device,$room,$pageHash,$selection);
    my $html = <<'MSW_IMPORT_EMBED_CSS';
<style>
html.msw-import-embedded,html.msw-import-embedded body {min-height:0!important;height:auto!important;margin:0!important;padding:0!important;background:var(--msw-import-card-bg,Canvas)!important;color:var(--msw-import-ink,CanvasText)!important}
html.msw-import-embedded body > :not(#msw-import-frame-card):not(script):not(style):not(link) {display:none!important}
#msw-import-frame-card {font:inherit;box-sizing:border-box;padding:12px;width:100%;max-width:100%;overflow-x:auto;background:var(--msw-import-card-bg,Canvas);color:var(--msw-import-ink,CanvasText)}
#msw-import-frame-card h3 {margin:0 0 8px;font-size:16px}
#msw-import-frame-card p {margin:8px 0;overflow-wrap:anywhere}
#msw-import-frame-card table {max-width:100%;border-spacing:4px}
#msw-import-frame-card td {vertical-align:top}
#msw-import-frame-card textarea,#msw-import-frame-card select,#msw-import-frame-card input:not([type=button]) {box-sizing:border-box;max-width:100%;border:1px solid var(--msw-import-border,currentColor);border-radius:6px;padding:7px;background:var(--msw-import-card-bg,Canvas);color:var(--msw-import-ink,CanvasText);font:inherit}
#msw-import-frame-card select {min-height:36px}
#msw-import-frame-card :is(button,input[type=button]) {margin:4px;min-height:36px;padding:7px 12px;border:1px solid var(--msw-import-border,currentColor);border-radius:7px;color:var(--msw-import-ink,CanvasText);background:var(--msw-import-soft,Canvas);font:inherit;cursor:pointer}
#msw-import-frame-card :is(#sat,#not,#saveconf,#saveconf1):not(:disabled) {background:#16803c!important;color:white!important;border-color:#16803c!important}
#msw-import-frame-card :is(button,input[type=button]):disabled {opacity:.55;cursor:default}
#msw-import-frame-card:not([data-selection='wizard']) #mode {display:none!important}
#msw-import-frame-card #help {white-space:normal!important;overflow-wrap:anywhere}
#msw-import-frame-status {white-space:pre-wrap;overflow-wrap:anywhere}
@media(max-width:720px){#msw-import-frame-card table,#msw-import-frame-card tbody,#msw-import-frame-card tr,#msw-import-frame-card td {display:block;width:auto!important;max-width:100%;box-sizing:border-box}#msw-import-frame-card textarea,#msw-import-frame-card select {width:100%!important;max-width:100%}#msw-import-frame-card textarea {min-height:72px}#msw-import-frame-card :is(#rawconfig1,#rawconfig2,#rawconfig3) {height:240px!important}}
#msw-import-frame-card.msw-import-modern {font-family:inherit;font-size:14px;line-height:1.45;padding:0;overflow:visible;min-width:0}
#msw-import-frame-card.msw-import-modern *,#msw-import-frame-card.msw-import-modern *::before,#msw-import-frame-card.msw-import-modern *::after {box-sizing:border-box;min-width:0}
#msw-import-frame-card.msw-import-modern > :not(.msw-import-form):not(#msw-import-frame-status):not(script):not(style) {display:none!important}
#msw-import-frame-card.msw-import-modern #msw-import-frame-status {margin:0;padding:0 20px;white-space:pre-wrap;overflow-wrap:anywhere}
#msw-import-frame-card.msw-import-modern #msw-import-frame-status:empty {display:none!important}
#msw-import-frame-card .msw-import-form {display:block;padding:17px 20px 0;width:100%;max-width:100%;}
#msw-import-frame-card .msw-import-intro {margin:0 0 16px;color:var(--msw-import-ink,CanvasText);opacity:.84;font-size:13px}
#msw-import-frame-card .msw-import-field {display:flex;flex-direction:column;gap:5px;margin:0 0 14px;min-width:0}
#msw-import-frame-card .msw-import-field label {display:block;font-weight:600;font-size:13px;overflow-wrap:anywhere}
#msw-import-frame-card .msw-import-field :is(textarea,select,input) {display:block;width:100%!important;max-width:100%!important;min-width:0!important;margin:0!important;padding:9px 10px!important;min-height:42px;border-radius:7px;line-height:1.35;box-sizing:border-box;background:var(--msw-import-card-bg,Canvas)!important;color:var(--msw-import-ink,CanvasText)!important}
#msw-import-frame-card .msw-import-field textarea {height:auto!important;min-height:54px!important;resize:vertical;font-family:ui-monospace,Consolas,monospace;font-size:13px;white-space:pre-wrap;overflow-wrap:anywhere}
#msw-import-frame-card .msw-import-field textarea.msw-import-long {min-height:160px!important}
#msw-import-frame-card .msw-import-field textarea[readonly],#msw-import-frame-card .msw-import-field textarea:disabled {background:var(--msw-import-soft,Canvas)!important;opacity:1}
#msw-import-frame-card .msw-import-grid {display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:0 12px}
#msw-import-frame-card .msw-import-detail {border:1px solid var(--msw-import-border,currentColor);border-radius:8px;background:var(--msw-import-soft,Canvas);margin:4px 0 14px;overflow:hidden}
#msw-import-frame-card .msw-import-detail summary {cursor:pointer;padding:11px 12px;font-size:13px;font-weight:600;color:var(--msw-import-accent,inherit);overflow-wrap:anywhere}
#msw-import-frame-card .msw-import-detailbody {padding:0 12px 12px}
#msw-import-frame-card .msw-import-detailbody .msw-import-field:last-child {margin-bottom:0}
#msw-import-frame-card .msw-import-note {display:flex;align-items:flex-start;gap:9px;background:color-mix(in srgb,#d9af3d 15%,var(--msw-import-card-bg,Canvas));border:1px solid color-mix(in srgb,#bb952c 46%,var(--msw-import-border,currentColor));border-radius:8px;padding:11px 12px;font-size:13px;line-height:1.4;overflow-wrap:anywhere}
#msw-import-frame-card .msw-import-note strong {display:block;margin-bottom:3px}
#msw-import-frame-card .msw-import-actions {display:flex;justify-content:space-between;align-items:center;gap:8px;flex-wrap:wrap;margin:15px -20px 0;padding:12px 20px;background:var(--msw-import-soft,Canvas);border-top:1px solid var(--msw-import-border,currentColor)}
#msw-import-frame-card .msw-import-actions :is(button,input[type=button]) {display:inline-flex!important;justify-content:center;align-items:center;max-width:100%;width:auto!important;min-height:42px;margin:0!important;white-space:normal!important;overflow-wrap:anywhere;font-size:13px;font-weight:600;padding:9px 14px!important}
#msw-import-frame-card .msw-import-actions input[type=button].msw-import-primary {background:#487b53!important;color:#fff!important;border-color:#487b53!important;margin-left:auto!important}
#msw-import-frame-card .msw-import-actions input[type=button].msw-import-primary:disabled {background:var(--msw-import-soft,Canvas)!important;color:var(--msw-import-ink,CanvasText)!important;border-color:var(--msw-import-border,currentColor)!important;opacity:.5}
#msw-import-frame-card .msw-import-convert {display:flex;align-items:center;gap:8px;flex-wrap:wrap;margin:-4px 0 14px;font-size:12px}
#msw-import-frame-card .msw-import-convert input {margin:0!important;max-width:100%;white-space:normal}
#msw-import-frame-card .msw-import-loading {font-size:12px;margin:0 0 10px;overflow-wrap:anywhere}
#msw-import-frame-card.msw-import-wizard-modern {overflow-x:hidden}
#msw-import-frame-card.msw-import-wizard-modern :is(table,tbody,tr,td) {max-width:100%!important;box-sizing:border-box;overflow-wrap:anywhere}
#msw-import-frame-card.msw-import-wizard-modern :is(textarea,select,input) {max-width:100%!important;box-sizing:border-box}
#msw-import-frame-card.msw-import-wizard-modern #mode {white-space:normal;overflow-wrap:anywhere}
@media (max-width:440px){#msw-import-frame-card .msw-import-form {padding:13px 13px 0}#msw-import-frame-card .msw-import-grid {grid-template-columns:1fr;gap:0}#msw-import-frame-card .msw-import-actions {margin-left:-13px;margin-right:-13px;padding:12px 13px}#msw-import-frame-card .msw-import-field :is(textarea,select,input) {font-size:16px}}
</style>
MSW_IMPORT_EMBED_CSS
    $html .= "<div id='msw-import-frame-card' data-selection='$selection' data-device='$device' data-session='$token'><h3>$label</h3><p>$hint</p><p id='msw-import-frame-status' role='status'></p>";
    $html .= ($panel // '') . '</div>';
    $html .= <<'MSW_IMPORT_EMBED_SCRIPT';
<script>
(function(){
 var root=document.getElementById('msw-import-frame-card');if(!root)return;
 var T=MSW_IMPORT_EMBED_TEXTS, owner=root.dataset.device, choice=root.dataset.selection, token=root.dataset.session;
 var status=root.querySelector('#msw-import-frame-status');
 var embedded=window.parent!==window;
 function tell(type,detail){if(embedded)window.parent.postMessage({mswImport:true,type:type,owner:owner,token:token,detail:detail||''},window.location.origin);}
 function resize(){tell('size',Math.ceil(root.getBoundingClientRect().height+12));}
 function isolate(){
   if(!embedded)return;
   try{
     var source=window.parent.document.getElementById('msw-device-generator');
     if(source){var css=window.parent.getComputedStyle(source);[['--msw-card','--msw-import-card-bg'],['--msw-ink','--msw-import-ink'],['--msw-border','--msw-import-border'],['--msw-soft','--msw-import-soft'],['--msw-accent','--msw-import-accent']].forEach(function(keys){var v=css.getPropertyValue(keys[0]).trim();if(v)document.documentElement.style.setProperty(keys[1],v);});}
     document.body.appendChild(root);document.documentElement.classList.add('msw-import-embedded');
   }catch(e){status.textContent=T.importFrameFailed;tell('error',T.importFrameFailed);}
 }
 function onReady(){
   isolate();
   if(typeof ResizeObserver==='function'){var ro=new ResizeObserver(resize);ro.observe(root);}
   tell('ready');resize();
 }
 // Let the existing engine initialize its isolated document, then move only its
 if(embedded&&choice!=='wizard'&&typeof window.FW_cmd==='function'){
   var nativeFrameCommand=window.FW_cmd;
   window.FW_cmd=function(url,cb){
     try{if(new URL(url,window.location.href).searchParams.get('cmd').trim()==='set '+owner+' notifyset no_trigger'){
       if(typeof cb==='function')cb('');return;
     }}catch(e){}
     return nativeFrameCommand.apply(this,arguments);
   };
 }
 function modernizeImport(){
   var panel=root.querySelector('#'+({at:'importAT',notify:'importNOTIFY',config:'importCONFIG'}[choice]));
   if(!panel)throw Error(T.importFrameFailed);
   function make(tag,cls,content){var el=document.createElement(tag);if(cls)el.className=cls;if(content)el.textContent=content;return el;}
   function old(id){var el=panel.querySelector('#'+id);if(!el)throw Error(T.importFrameFailed+' ('+id+')');return el;}
   function field(container,control,caption,rows,long){
     var box=make('div','msw-import-field'),label=make('label','',caption);
     label.htmlFor=control.id;box.appendChild(label);
     if(control.tagName==='TEXTAREA'){control.rows=rows||2;if(long)control.classList.add('msw-import-long');}
     box.appendChild(control);container.appendChild(box);return control;
   }
   function grid(container){var row=make('div','msw-import-grid');container.appendChild(row);return row;}
   function details(container){var d=make('details','msw-import-detail'),body=make('div','msw-import-detailbody');d.appendChild(make('summary','',T.modernImportDetails));d.appendChild(body);container.appendChild(d);return body;}
   function raw(container,control){control.disabled=false;control.readOnly=true;field(container,control,T.modernImportRaw,6,true);}
   function warning(container,msg){var note=make('div','msw-import-note'),symbol=make('span','','\u26a0'),body=make('div');symbol.setAttribute('aria-hidden','true');body.appendChild(make('strong','',T.modernImportWarningTitle));body.appendChild(make('span','',msg+' '+T.modernImportApplyNotice));note.appendChild(symbol);note.appendChild(body);container.appendChild(note);}
   var form=make('section','msw-import-form');
   form.appendChild(make('p','msw-import-intro',T['modernImportIntro'+choice.charAt(0).toUpperCase()+choice.slice(1)]));
   var apply;
   if(choice==='at'||choice==='notify'){
     var picker=panel.querySelector('select');if(!picker)throw Error(T.importFrameFailed);
     picker.id='msw-import-source';
     if(picker.options.length)picker.options[0].textContent=T.modernImportSelect;
     field(form,picker,choice==='at'?T.modernImportChooseAt:T.modernImportChooseNotify);
     var loading=make('p','msw-import-loading');loading.setAttribute('role','status');loading.hidden=true;form.appendChild(loading);
     var fields,tech,row;
     if(choice==='at'){
       fields=['def','defcmd','deftspec','defflag','trigtime'].map(old);
       apply=old('sat');
       // Native converter uses defcmd for the command and deftspec for the timespec.
       field(form,fields[1],T.modernImportCommand,2);
       row=grid(form);field(row,fields[2],T.modernImportTimespec,1);field(row,fields[4],T.modernImportTriggerTime,1);
       tech=details(form);field(tech,fields[0],T.modernImportDefinition,2);field(tech,fields[3],T.modernImportDefFlag,1);raw(tech,old('rawconfig1'));
       apply.value=T.importAt;apply.onclick=function(){window.saveat();};
     }else{
       fields=['defnotify','comandnotify','trigdev','trigevent','globaltest','notifytest'].map(old);
       apply=old('not');
       row=grid(form);field(row,fields[2],T.modernImportTriggerDevice,1);field(row,fields[3],T.modernImportTriggerEvent,1);
       field(form,fields[1],T.modernImportCommand,2);
       tech=details(form);field(tech,fields[0],T.modernImportDefinition,2);field(tech,fields[4],T.modernImportControl,2);field(tech,fields[5],T.modernImportMappedCommand,2);raw(tech,old('rawconfig2'));
       apply.value=T.importNotify;apply.onclick=function(){window.savenot();};
     }
     // The old asynchronous loaders can leave a previous selection enabled or apply replies out of order.
     // Reuse the native parsing routines but allow only the latest source reply to enable Import.
     var requestId=0;
     picker.removeAttribute('onchange');picker.onchange=function(){
       var serial=++requestId,value=picker.value;apply.disabled=true;
       fields.forEach(function(el){el.value='';});loading.hidden=true;
       if(value==='empty'||!value)return;
       loading.textContent=T.modernImportSourceLoading;loading.hidden=false;
       try{FW_cmd(FW_root+'?cmd='+encodeURIComponent('set '+owner+' '+(choice==='at'?'loadat':'loadnotify')+' '+value)+'&XHR=1',function(reply){
         if(serial!==requestId||picker.value!==value)return;
         try{
           if(typeof reply!=='string'||!reply.trim()||(choice==='at'&&reply.split('[TRENNER]').length!==4))throw Error(T.modernImportSourceError);
           if(choice==='at')window.setat1(reply);else window.setnotify1(reply);
           loading.hidden=true;apply.disabled=false;
         }catch(e){apply.disabled=true;fields.forEach(function(el){el.value='';});loading.textContent=T.modernImportSourceError;loading.hidden=false;}
         resize();
       });}catch(e){loading.textContent=T.modernImportSourceError;loading.hidden=false;}
     };
     apply.disabled=true;
     warning(form,choice==='at'?T.modernImportWarnAt:T.modernImportWarnNotify);
   }else{
     var data=old('rawconfig3'),convert=old('convert');apply=old('saveconf1');
     field(form,data,T.modernImportConfigLabel,8,true);
     var controls=make('div','msw-import-convert'),format=make('span');controls.appendChild(convert);controls.appendChild(format);form.appendChild(controls);
     // The native save still requires HEX. Validate both cases, ignore harmless surrounding whitespace,
     // and convert UTF-8 bytes symmetrically in this new presentation only.
     function isHex(){return /^(?:[0-9a-fA-F]{2})+$/.test(data.value.trim());}
     function syncFormat(){var hex=isHex();convert.value=hex?T.modernImportToText:T.modernImportToHex;apply.value=T.importConfig;apply.disabled=!hex;convert.disabled=!data.value.trim();format.textContent=hex?T.modernImportHex:T.modernImportText;}
     data.removeAttribute('onpaste');data.addEventListener('input',syncFormat);
     convert.removeAttribute('onclick');convert.onclick=function(){
       try{if(isHex()){var pairs=data.value.trim().match(/.{2}/g);data.value=new TextDecoder('utf-8',{fatal:true}).decode(Uint8Array.from(pairs,function(p){return parseInt(p,16);}));}
         else{data.value=Array.from(new TextEncoder().encode(data.value),function(n){return n.toString(16).padStart(2,'0');}).join('');}
         syncFormat();status.textContent='';
       }catch(e){status.textContent=T.modernImportConversionError;}
       resize();
     };
     apply.removeAttribute('onclick');apply.onclick=function(){window.saveconfig('rawconfig3');};syncFormat();
     warning(form,T.modernImportWarnConfig);
   }
   var actions=make('div','msw-import-actions'),back=make('button','',T.back);back.type='button';back.onclick=function(){tell('back');};
   apply.classList.add('msw-import-primary');actions.appendChild(back);actions.appendChild(apply);form.appendChild(actions);
   root.appendChild(form);root.classList.add('msw-import-modern');
 }

 var attempts=0, timer=setInterval(function(){
   var mode=root.querySelector('#mode');
   if(typeof window.conf!=='function'||!mode||mode.textContent.indexOf('Wizard Version:')===-1){
     if(++attempts>200){clearInterval(timer);isolate();status.textContent=T.importFrameFailed;tell('error',T.importFrameFailed);resize();}return;
   }
   clearInterval(timer);
   // Reuse the native command, but keep navigation inside our dialogue until it
   // has succeeded. No changes whatsoever to the old saveconfig or JS file.
   var saving=false;
   function submitImport(value,hexRequired){
       if(saving||(!embedded&&!window.confirm(T.legacySaveConfirm)))return;
       if(!value||(hexRequired&&!(/^(?:[0-9a-fA-F]{2})+$/.test(value.trim())))){status.textContent=T.importHexRequired;return;}
       if(!hexRequired){value=Array.from(new TextEncoder().encode(value),function(n){return n.toString(16).padStart(2,'0');}).join('');}
       saving=true;status.textContent=T.importSaving;tell('saving');
       var controls=Array.from(root.querySelectorAll('button,input[type=button]')).filter(function(e){return !e.disabled;});
       controls.forEach(function(e){e.disabled=true;});
       var finished=false;
       var timeout=setTimeout(function(){if(!finished){finished=true;status.textContent=T.importSaveUncertain;tell('uncertain');}},20000);
       try{FW_cmd(FW_root+'?cmd='+encodeURIComponent('set '+owner+' generatorImportApply '+token+' confirmed '+value.trim())+'&XHR=1',function(reply){
         if(finished)return;finished=true;clearTimeout(timeout);
         if(String(reply==null?'':reply).trim()){
           saving=false;controls.forEach(function(e){e.disabled=false;});status.textContent=String(reply);tell('saveError',String(reply));return;
         }
         status.textContent=T.importSaved;tell('saved');
       });}catch(e){if(!finished){finished=true;clearTimeout(timeout);saving=false;controls.forEach(function(el){el.disabled=false;});status.textContent=String(e);tell('saveError',String(e));}}
   }
   if(typeof window.saveconfig==='function'){
     var original=window.saveconfig;
     window.saveconfig=function(field,kind){
       if(!embedded){if(window.confirm(T.legacySaveConfirm))return original.apply(this,arguments);return;}
       var input=document.getElementById(field);
       submitImport(input&&input.value,true);
     };
   }
   // V9 copies only the two template routines that previously navigated directly.
   // Their native conversions stay unchanged, but their final save uses this dialogue.
   if(embedded&&choice==='wizard'){
window.saveempty=function(){
 var value=document.getElementById('rawconfig10').value;
 value=value.replace(/#\[sp\]/g,' ').replace(/#\[se\]/g,';').replace(/#\[dp\]/g,':').replace(/#\[bs\]/g,'\\').replace(/#\[ko\]/g,',').replace(/#\[wa\]/g,'|').replace(/#\[st\]/g,"'");
 submitImport(str2hex(changevar(value)),true);
};
window.starttemplate=function(template){
	closeall();	
	if (jump == "nojump")
	{
	}
	
	if (document.getElementById('rawconfig10').value =="")
	{
	document.getElementById('rawconfig10').value = configtemplate.join("\n");
	}
	
	var tmplsatz = template.split("\n");
	var len= tmplsatz.length;
	var newtmp = "";
	
	for (lines=0; lines<len; lines++){
		if (jump != "nojump")
		{
			
			if (tmplsatz[lines] != jump)
			{
				tmplsatz[lines]="# abgearbeitet";
	            newtemplate = tmplsatz.join("\n");
				continue;
			}
			else{
				jump = "nojump";
			}
		}
	
		if (tmplsatz[lines].match(/^#/))
		{
			continue;
		}
		
	var aktline = tmplsatz[lines];

	schreibespeicher(aktline);
	tmplsatz[lines]="# abgearbeitet";
	newtemplate = tmplsatz.join("\n");
	
    var check = testline(aktline,newtemplate);
	
	if ( check == "jump" )
	{
	data = document.getElementById('emptyarea').value;
	starttemplate(data);
	break;
	}
	
	if ( check == "stop" )
	{
	break;
	}

	tmplsatz[lines]="# abgearbeitet";
	execcmd(aktline); // durchreichung von set befehlen
	}
	
	if (len <= lines)
	{
		if (nosave =="0"){
		var out ="Configfile wurde erstellt !  .... wird gespeichert .....";
		}
		else{
		var out ="Configfile wurde erstellt.<br><input type='button' value='MSwitch erstellen' onclick='javascript: saveempty()'>";
		}
	document.getElementById('importTemplate1').innerHTML = out;
	conf = document.getElementById('rawconfig10').value;

	if (nosave =="1"){
	// cookie setzen
	var jetzt = new Date();
	var Verfall = 1000 * 60 * 60 *12;
	var Auszeit = new Date(jetzt.getTime() + Verfall);
	var Wert = document.getElementById('emptyarea').value.split("\n");;
	Wert=Wert.join("[TRENNER]");
	document.cookie = "Mswitch_template" + "=" + Wert + "; expires=" + Auszeit.toGMTString() + ";";
	//
	}

	if (nosave =="0"){
		
		
		
	/* 		
	$test =~ s/#\[dp\]/:/g;
	$test =~ s/#\[pt\]/./g;
    $test =~ s/#\[ti\]/~/g;
    $test =~ s/#\[se\]/;/g;
    $test =~ s/#\[dp\]/:/g;
    $test =~ s/\(DAYS\)/|/g;
    $test =~ s/#\[ko\]/,/g;     #neu
    $test =~ s/#\[bs\]/\\/g; 
		
		 */
		
/* 		
 	conf = conf.replace(/#\[nl\]/g,'\n');
	
	conf = conf.replace(/#\[tab\]/g,'\t'); */
	conf = conf.replace(/#\[sp\]/g,' ');
	conf = conf.replace(/#\[se\]/g,';');	
	conf = conf.replace(/#\[dp\]/g,':');
	conf = conf.replace(/#\[bs\]/g,'\\');
	conf = conf.replace(/#\[ko\]/g,',');
	conf = conf.replace(/#\[wa\]/g,'|');
	conf = conf.replace(/#\[st\]/g,'\'');
		 
		
		
		
		//alert("change");
		
		
		
		
		document.getElementById('rawconfig10').value=conf;
		conf= str2hex(changevar(conf));
		var nm = devicename;
		var def = nm+' saveconfig '+conf;
		
		
		//alert("save");
		//return;
		
		submitImport(conf,true);
		}
	}
	return;	
};


   }
   var choices={at:['importAT','importat'],notify:['importNOTIFY','importnotify'],config:['importCONFIG','config']};
   try{if(choices[choice])window.conf(choices[choice][0],choices[choice][1]);if(embedded){if(choices[choice])modernizeImport();else root.classList.add('msw-import-wizard-modern');}onReady();}
   catch(e){isolate();status.textContent=T.importFrameFailed+': '+String(e);tell('error',status.textContent);resize();}
 },100);
})();
</script>
MSW_IMPORT_EMBED_SCRIPT
    $html =~ s/MSW_IMPORT_EMBED_TEXTS/$json/;
    return $html;
}

sub MSwitch_Generator_HTML {
    my ($name, $language, $manual) = @_;
    my $html = <<'MSW_GENERATOR_HTML';
<style>
#msw-device-generator {margin:10px 0 14px;padding:12px;border:1px solid var(--msw-border,currentColor);border-radius:10px;background:var(--msw-card,transparent);color:var(--msw-ink,inherit)}
#msw-device-generator summary {cursor:pointer;font-weight:650;font-size:15px;color:var(--msw-accent,inherit)}
#msw-device-generator [hidden] {display:none!important}
#msw-device-generator .msw-wz-body {padding-top:12px;max-width:740px}
#msw-device-generator .msw-wz-progress {display:flex;gap:4px;margin:0 0 12px}
#msw-device-generator .msw-wz-progress span {height:4px;flex:1;background:var(--msw-border,currentColor);opacity:.45;border-radius:4px}
#msw-device-generator .msw-wz-progress span[data-done="1"] {background:var(--msw-accent,inherit);opacity:1}
#msw-device-generator h3 {margin:0 0 10px;font-size:17px}
#msw-device-generator label {display:block;margin:10px 0 4px;font-weight:600}
#msw-device-generator :is(input,select) {display:block;width:100%;max-width:100%;min-height:36px;font:inherit;color:var(--msw-ink,inherit);background:var(--msw-card,transparent);border:1px solid var(--msw-border,currentColor);border-radius:6px;padding:6px 8px}
#msw-device-generator .msw-wz-actions {display:flex;justify-content:space-between;align-items:center;gap:7px;flex-wrap:wrap;margin-top:14px}
#msw-device-generator button {font:inherit;min-height:36px;padding:7px 12px;border:1px solid var(--msw-border,currentColor);border-radius:7px;color:var(--msw-ink,inherit);background:var(--msw-soft,transparent);cursor:pointer}
#msw-device-generator button:disabled {opacity:.5;cursor:default}
#msw-device-generator button.msw-wz-primary {background:#16803c!important;color:white!important;border-color:#16803c!important;font-weight:650}
#msw-device-generator p {margin:7px 0;overflow-wrap:anywhere}
#msw-device-generator .msw-wz-note {color:var(--msw-muted,inherit);font-size:12px}
#msw-device-generator .msw-wz-result {padding:10px;background:var(--msw-soft,transparent);border-radius:7px;white-space:pre-wrap;overflow-wrap:anywhere}
#msw-device-generator .msw-wz-error {color:#b91c1c;font-weight:600;white-space:pre-wrap;overflow-wrap:anywhere}
#msw-device-generator .msw-wz-open {display:inline-block;margin-top:10px;color:var(--msw-accent,inherit);font-weight:600}
#msw-device-generator .msw-wz-confirm {display:flex;align-items:flex-start;gap:8px;margin:12px 0}
#msw-device-generator .msw-wz-confirm input {width:auto;min-height:0;flex:0 0 auto;margin:3px 0 0}
#msw-device-generator .msw-wz-confirm span {flex:1}

html body .msw-wz-focus-hidden.msw-wz-focus-hidden,
#content .msw-wz-focus-hidden.msw-wz-focus-hidden,
#msw-modern-root .msw-wz-focus-hidden.msw-wz-focus-hidden,
#msw-modern-root #msw-device-generator[open] ~ :not(script):not(style) {display:none!important}
#msw-device-generator .msw-wz-extra {border:1px solid var(--msw-border,currentColor);border-radius:7px;padding:10px;margin:12px 0}
#msw-device-generator .msw-wz-extra > summary {font-size:13px;font-weight:600}
#msw-device-generator .msw-wz-action {padding:10px 0;border-bottom:1px solid var(--msw-border,currentColor);margin-bottom:10px}
#msw-device-generator .msw-wz-action h4 {margin:0 0 8px;font-size:14px}
#msw-device-generator .msw-wz-inline {display:grid;grid-template-columns:repeat(auto-fit,minmax(125px,1fr));gap:8px;align-items:end}
#msw-device-generator .msw-wz-inline label {margin-top:5px}
#msw-device-generator .msw-wz-check {display:flex;align-items:flex-start;gap:8px;font-weight:400}
#msw-device-generator .msw-wz-check input {width:auto!important;min-height:0!important;margin:3px 0 0;flex:0 0 auto}
#msw-device-generator .msw-wz-weekdays {display:flex;flex-wrap:wrap;gap:8px}
#msw-device-generator .msw-wz-weekdays label {display:flex;align-items:center;gap:4px;margin:0;font-weight:400}
#msw-device-generator .msw-wz-weekdays input {width:auto;min-height:0}
#msw-device-generator .msw-wz-smallbutton {min-height:32px;font-size:13px}
#msw-device-generator .msw-wz-import-dialog {box-sizing:border-box;width:min(960px,calc(100vw - 24px));max-width:calc(100vw - 24px);max-height:calc(100dvh - 28px);margin:auto;padding:0;border:1px solid var(--msw-border,currentColor);border-radius:12px;background:var(--msw-card,Canvas);color:var(--msw-ink,CanvasText);box-shadow:0 12px 45px #0005;overflow:auto;z-index:10001}
#msw-device-generator .msw-wz-import-dialog:not([open]) {display:none!important}
#msw-device-generator .msw-wz-import-dialog::backdrop {background:#0007}
#msw-device-generator .msw-wz-import-head {display:flex;align-items:center;justify-content:space-between;gap:12px;padding:10px 14px;position:sticky;top:0;background:var(--msw-card,Canvas);border-bottom:1px solid var(--msw-border,currentColor);z-index:1}
#msw-device-generator .msw-wz-import-head h3 {margin:0;font-size:16px}
#msw-device-generator .msw-wz-import-frame {display:block;width:100%;height:min(68vh,620px);border:0;background:var(--msw-card,Canvas)}
#msw-device-generator .msw-wz-import-status {padding:8px 14px;margin:0;white-space:pre-wrap;overflow-wrap:anywhere}
#msw-device-generator .msw-wz-import-dialog.msw-wz-import-modern {width:min(680px,calc(100vw - 20px));max-width:calc(100vw - 20px);border-radius:14px;max-height:calc(100dvh - 20px);overscroll-behavior:contain}
#msw-device-generator .msw-wz-import-modern .msw-wz-import-head {padding:17px 20px;gap:8px}
#msw-device-generator .msw-wz-import-modern .msw-wz-import-head h3 {font-size:18px;line-height:1.3;overflow-wrap:anywhere}
#msw-device-generator .msw-wz-import-modern .msw-wz-import-head button {flex:0 0 auto;min-height:36px;font-size:13px;max-width:45%;overflow-wrap:anywhere}
#msw-device-generator .msw-wz-import-tabs {display:grid;grid-template-columns:repeat(3,minmax(0,1fr));gap:4px;margin:14px 20px 0;padding:4px;background:var(--msw-soft,Canvas);border:1px solid var(--msw-border,currentColor);border-radius:9px;min-width:0}
#msw-device-generator .msw-wz-import-tabs[hidden] {display:none!important}
#msw-device-generator .msw-wz-import-tabs button {border:1px solid transparent;min-width:0;color:var(--msw-ink,inherit);background:transparent;overflow-wrap:anywhere;font-size:13px;padding:8px 4px;line-height:1.2}
#msw-device-generator .msw-wz-import-tabs button[aria-pressed=true] {border-color:var(--msw-border,currentColor);background:var(--msw-card,Canvas);color:var(--msw-accent,inherit);font-weight:600}
#msw-device-generator .msw-wz-import-modern .msw-wz-import-status[hidden] {display:none!important}
@media(max-width:440px){#msw-device-generator .msw-wz-import-modern .msw-wz-import-head {padding:12px 13px}#msw-device-generator .msw-wz-import-modern .msw-wz-import-head h3 {font-size:16px}#msw-device-generator .msw-wz-import-tabs {margin:10px 13px 0} }
#msw-device-generator .msw-wz-import-launch {display:flex;flex-wrap:wrap;gap:8px;align-items:center;margin-top:8px}
#msw-device-generator .msw-wz-import-switch-note {margin:8px 20px 0;font-size:12px;line-height:1.35;color:var(--msw-muted,inherit);overflow-wrap:anywhere}
@media(max-width:440px){#msw-device-generator .msw-wz-import-switch-note {margin:8px 13px 0}}
</style>
<details class="msw-wizard" id="msw-device-generator" data-owner="MSW_GENERATOR_OWNER" data-language="MSW_GENERATOR_LANGUAGE" MSW_GENERATOR_OPEN>
 <summary data-wz-t="title">MSW_GENERATOR_TITLE</summary>
 <div class="msw-wz-body">
  <div class="msw-wz-progress" aria-hidden="true"><span></span><span></span><span></span><span></span><span></span><span></span></div>
  <div class="msw-wz-note" data-wz="step" aria-live="polite"></div>
  <section data-wz-page="0">
   <h3 data-wz-t="nameTitle"></h3>
   <p data-wz-t="nameHint"></p>
   <details class="msw-wz-extra" data-wz="importOptions" ><summary data-wz-t="importOptions"></summary>
    <p data-wz-t="importHint"></p>
    MSW_GENERATOR_IMPORT_ENTRY
   </details>
   <label for="msw-wz-name" data-wz-t="name"></label>
   <input id="msw-wz-name" type="text" maxlength="80" readonly aria-readonly="true" autocomplete="off">
   <label for="msw-wz-mode" data-wz-t="mode"></label>
   <select id="msw-wz-mode">
    <option value="Notify">Notify</option>
    <option value="Full">Full</option>
    <option value="Dummy">Dummy</option>
   </select>
   <p class="msw-wz-note" data-wz="modeHint"></p>
  </section>
  <section data-wz-page="1" hidden>

   <h3 data-wz-t="triggerTitle1"></h3>
   <label for="msw-wz-kind1" data-wz-t="kind"></label><select id="msw-wz-kind1"><option value="event" data-wz-t="kindEvent"></option><option value="time" data-wz-t="kindTime"></option><option value="both" data-wz-t="kindBoth"></option><option value="manual" data-wz-t="kindManual"></option></select>
   <p class="msw-wz-note" data-wz="manualHint1" data-wz-t="manualHint" hidden></p>
   <div data-wz="eventbox1">
    <label for="msw-wz-source1" data-wz-t="source"></label><select id="msw-wz-source1"></select>
    <label for="msw-wz-match1" data-wz-t="match"></label><select id="msw-wz-match1"><option value="exact" data-wz-t="exact"></option><option value="reading" data-wz-t="anyReading"></option></select>
    <div data-wz="exactbox1">
     <label for="msw-wz-observed1" data-wz-t="events"></label><select id="msw-wz-observed1"></select>
     <label for="msw-wz-readings1" data-wz-t="readings"></label><select id="msw-wz-readings1"></select>
     <label for="msw-wz-event1" data-wz-t="event"></label><input id="msw-wz-event1" type="text" maxlength="180" placeholder="state:on" autocomplete="off">
     <p class="msw-wz-note" data-wz-t="matchHint"></p>
    </div>
    <div data-wz="readingbox1" hidden><label for="msw-wz-reading1" data-wz-t="readingName"></label><select id="msw-wz-reading1"></select><p class="msw-wz-note" data-wz-t="anyHint"></p></div>
    <button type="button" class="msw-wz-smallbutton" data-wz="refresh1" data-wz-t="refresh"></button>
    <p class="msw-wz-note" data-wz-t="eventHint"></p>
   </div>
   <div data-wz="timebox1" hidden>
    <label for="msw-wz-schedule1" data-wz-t="schedule"></label><select id="msw-wz-schedule1"><option value="fixed" data-wz-t="fixed"></option><option value="interval" data-wz-t="intervalSchedule"></option><option value="random" data-wz-t="randomSchedule"></option></select>
    <div data-wz="fixedbox1">
     <label for="msw-wz-clock1" data-wz-t="clock"></label><input id="msw-wz-clock1" type="time" min="00:01" max="23:59" step="60">
     <details class="msw-wz-extra"><summary data-wz-t="moreTimes"></summary><div class="msw-wz-inline"><div><label for="msw-wz-clockExtra1_1" data-wz-t="clock2"></label><input id="msw-wz-clockExtra1_1" type="time" min="00:01" max="23:59"></div><div><label for="msw-wz-clockExtra2_1" data-wz-t="clock3"></label><input id="msw-wz-clockExtra2_1" type="time" min="00:01" max="23:59"></div></div></details>
    </div>
    <div data-wz="rangebox1" hidden><div class="msw-wz-inline"><div><label for="msw-wz-from1" data-wz-t="from"></label><input id="msw-wz-from1" type="time" min="00:01" max="23:59"></div><div><label for="msw-wz-to1" data-wz-t="to"></label><input id="msw-wz-to1" type="time" min="00:01" max="23:59"></div></div>
     <div data-wz="intervalbox1"><label for="msw-wz-interval1" data-wz-t="intervalMinutes"></label><input id="msw-wz-interval1" type="number" min="5" max="240" step="1" value="30"></div>
     <p class="msw-wz-note" data-wz-t="rangeHint"></p>
    </div>
    <label for="msw-wz-days1" data-wz-t="days"></label><select id="msw-wz-days1"><option value="daily" data-wz-t="daily"></option><option value="weekdays" data-wz-t="weekdays"></option><option value="weekend" data-wz-t="weekend"></option><option value="custom" data-wz-t="customDays"></option></select>
    <div class="msw-wz-weekdays" data-wz="customDays1" hidden>
    <label><input type="checkbox" value="1" data-wz-weekday="1"><span data-wz-t="day1"></span></label><label><input type="checkbox" value="2" data-wz-weekday="1"><span data-wz-t="day2"></span></label><label><input type="checkbox" value="3" data-wz-weekday="1"><span data-wz-t="day3"></span></label><label><input type="checkbox" value="4" data-wz-weekday="1"><span data-wz-t="day4"></span></label><label><input type="checkbox" value="5" data-wz-weekday="1"><span data-wz-t="day5"></span></label><label><input type="checkbox" value="6" data-wz-weekday="1"><span data-wz-t="day6"></span></label><label><input type="checkbox" value="7" data-wz-weekday="1"><span data-wz-t="day7"></span></label>
    </div>
    <p class="msw-wz-note" data-wz-t="timeHint"></p>
   </div>
  </section>
  <section data-wz-page="2" hidden>
<h3 data-wz-t="actionTitle1"></h3>
   <div class="msw-wz-action" data-wz="action1_1" >
    <h4 data-wz-t="action1"></h4>
    <label for="msw-wz-target1_1" data-wz-t="target"></label><select id="msw-wz-target1_1"></select>
    <label for="msw-wz-command1_1" data-wz-t="command"></label><select id="msw-wz-command1_1"></select>
    <div data-wz="argbox1_1" hidden><label for="msw-wz-arg1_1" data-wz-t="argument"></label><input id="msw-wz-arg1_1" type="text" maxlength="100" autocomplete="off">
    <select id="msw-wz-enum1_1" hidden data-wz-label="argument"></select><p class="msw-wz-note" data-wz="argHint1_1"></p></div>
    <details class="msw-wz-extra"><summary data-wz-t="actionOptions"></summary>
     <p class="msw-wz-note" data-wz-t="delayHint"></p>
     <label for="msw-wz-delay1_1" data-wz-t="delaySeconds"></label><input id="msw-wz-delay1_1" type="number" min="0" max="86400" step="1" value="0">
     <label for="msw-wz-check1_1" data-wz-t="checkCondition"></label><select id="msw-wz-check1_1"><option value="before" data-wz-t="checkBefore"></option><option value="both" data-wz-t="checkBoth"></option><option value="after" data-wz-t="checkAfter"></option></select>
     <label class="msw-wz-check"><input id="msw-wz-condEnabled1_1" type="checkbox"><span data-wz-t="conditionEnabled"></span></label>
     <div data-wz="condbox1_1" hidden>
      <label for="msw-wz-condDevice1_1" data-wz-t="condDevice"></label><select id="msw-wz-condDevice1_1"></select>
      <label for="msw-wz-condReading1_1" data-wz-t="readingName"></label><select id="msw-wz-condReading1_1"></select>
      <label for="msw-wz-condOp1_1" data-wz-t="comparison"></label><select id="msw-wz-condOp1_1"><option value="eq" data-wz-t="opEq"></option><option value="ne" data-wz-t="opNe"></option><option value="==" data-wz-t="opNumEq"></option><option value="!=" data-wz-t="opNumNe"></option><option value="<" data-wz-t="opLt"></option><option value="<=" data-wz-t="opLe"></option><option value=">" data-wz-t="opGt"></option><option value=">=" data-wz-t="opGe"></option></select>
      <label for="msw-wz-condValue1_1" data-wz-t="comparisonValue"></label><input id="msw-wz-condValue1_1" type="text" maxlength="80" autocomplete="off">
     </div>
     <p class="msw-wz-note" data-wz-t="actionWindowHint"></p><div class="msw-wz-inline"><div><label for="msw-wz-windowFrom1_1" data-wz-t="windowFrom"></label><input id="msw-wz-windowFrom1_1" type="time" ></div><div><label for="msw-wz-windowTo1_1" data-wz-t="windowTo"></label><input id="msw-wz-windowTo1_1" type="time" ></div></div>
     <label for="msw-wz-repeat1_1" data-wz-t="repeatCount"></label><input id="msw-wz-repeat1_1" type="number" min="0" max="5" step="1" value="0">
     <div data-wz="repeatbox1_1" hidden><label for="msw-wz-repeatInterval1_1" data-wz-t="repeatSeconds"></label><input id="msw-wz-repeatInterval1_1" type="number" min="10" max="3600" step="1" value="10"><label class="msw-wz-check"><input id="msw-wz-repeatCheck1_1" type="checkbox"><span data-wz-t="repeatCheck"></span></label><p class="msw-wz-note" data-wz-t="repeatHint"></p></div>
     <label class="msw-wz-check"><input id="msw-wz-stop1_1" type="checkbox"><span data-wz-t="stopFollowing"></span></label>
    </details>
   </div>
   <div class="msw-wz-action" data-wz="action1_2" hidden>
    <h4 data-wz-t="action2"></h4>
    <label for="msw-wz-target1_2" data-wz-t="target"></label><select id="msw-wz-target1_2"></select>
    <label for="msw-wz-command1_2" data-wz-t="command"></label><select id="msw-wz-command1_2"></select>
    <div data-wz="argbox1_2" hidden><label for="msw-wz-arg1_2" data-wz-t="argument"></label><input id="msw-wz-arg1_2" type="text" maxlength="100" autocomplete="off">
    <select id="msw-wz-enum1_2" hidden data-wz-label="argument"></select><p class="msw-wz-note" data-wz="argHint1_2"></p></div>
    <details class="msw-wz-extra"><summary data-wz-t="actionOptions"></summary>
     <p class="msw-wz-note" data-wz-t="delayHint"></p>
     <label for="msw-wz-delay1_2" data-wz-t="delaySeconds"></label><input id="msw-wz-delay1_2" type="number" min="0" max="86400" step="1" value="0">
     <label for="msw-wz-check1_2" data-wz-t="checkCondition"></label><select id="msw-wz-check1_2"><option value="before" data-wz-t="checkBefore"></option><option value="both" data-wz-t="checkBoth"></option><option value="after" data-wz-t="checkAfter"></option></select>
     <label class="msw-wz-check"><input id="msw-wz-condEnabled1_2" type="checkbox"><span data-wz-t="conditionEnabled"></span></label>
     <div data-wz="condbox1_2" hidden>
      <label for="msw-wz-condDevice1_2" data-wz-t="condDevice"></label><select id="msw-wz-condDevice1_2"></select>
      <label for="msw-wz-condReading1_2" data-wz-t="readingName"></label><select id="msw-wz-condReading1_2"></select>
      <label for="msw-wz-condOp1_2" data-wz-t="comparison"></label><select id="msw-wz-condOp1_2"><option value="eq" data-wz-t="opEq"></option><option value="ne" data-wz-t="opNe"></option><option value="==" data-wz-t="opNumEq"></option><option value="!=" data-wz-t="opNumNe"></option><option value="<" data-wz-t="opLt"></option><option value="<=" data-wz-t="opLe"></option><option value=">" data-wz-t="opGt"></option><option value=">=" data-wz-t="opGe"></option></select>
      <label for="msw-wz-condValue1_2" data-wz-t="comparisonValue"></label><input id="msw-wz-condValue1_2" type="text" maxlength="80" autocomplete="off">
     </div>
     <p class="msw-wz-note" data-wz-t="actionWindowHint"></p><div class="msw-wz-inline"><div><label for="msw-wz-windowFrom1_2" data-wz-t="windowFrom"></label><input id="msw-wz-windowFrom1_2" type="time" ></div><div><label for="msw-wz-windowTo1_2" data-wz-t="windowTo"></label><input id="msw-wz-windowTo1_2" type="time" ></div></div>
     <label for="msw-wz-repeat1_2" data-wz-t="repeatCount"></label><input id="msw-wz-repeat1_2" type="number" min="0" max="5" step="1" value="0">
     <div data-wz="repeatbox1_2" hidden><label for="msw-wz-repeatInterval1_2" data-wz-t="repeatSeconds"></label><input id="msw-wz-repeatInterval1_2" type="number" min="10" max="3600" step="1" value="10"><label class="msw-wz-check"><input id="msw-wz-repeatCheck1_2" type="checkbox"><span data-wz-t="repeatCheck"></span></label><p class="msw-wz-note" data-wz-t="repeatHint"></p></div>
     <label class="msw-wz-check"><input id="msw-wz-stop1_2" type="checkbox"><span data-wz-t="stopFollowing"></span></label>
    </details>
   </div>
   <div class="msw-wz-action" data-wz="action1_3" hidden>
    <h4 data-wz-t="action3"></h4>
    <label for="msw-wz-target1_3" data-wz-t="target"></label><select id="msw-wz-target1_3"></select>
    <label for="msw-wz-command1_3" data-wz-t="command"></label><select id="msw-wz-command1_3"></select>
    <div data-wz="argbox1_3" hidden><label for="msw-wz-arg1_3" data-wz-t="argument"></label><input id="msw-wz-arg1_3" type="text" maxlength="100" autocomplete="off">
    <select id="msw-wz-enum1_3" hidden data-wz-label="argument"></select><p class="msw-wz-note" data-wz="argHint1_3"></p></div>
    <details class="msw-wz-extra"><summary data-wz-t="actionOptions"></summary>
     <p class="msw-wz-note" data-wz-t="delayHint"></p>
     <label for="msw-wz-delay1_3" data-wz-t="delaySeconds"></label><input id="msw-wz-delay1_3" type="number" min="0" max="86400" step="1" value="0">
     <label for="msw-wz-check1_3" data-wz-t="checkCondition"></label><select id="msw-wz-check1_3"><option value="before" data-wz-t="checkBefore"></option><option value="both" data-wz-t="checkBoth"></option><option value="after" data-wz-t="checkAfter"></option></select>
     <label class="msw-wz-check"><input id="msw-wz-condEnabled1_3" type="checkbox"><span data-wz-t="conditionEnabled"></span></label>
     <div data-wz="condbox1_3" hidden>
      <label for="msw-wz-condDevice1_3" data-wz-t="condDevice"></label><select id="msw-wz-condDevice1_3"></select>
      <label for="msw-wz-condReading1_3" data-wz-t="readingName"></label><select id="msw-wz-condReading1_3"></select>
      <label for="msw-wz-condOp1_3" data-wz-t="comparison"></label><select id="msw-wz-condOp1_3"><option value="eq" data-wz-t="opEq"></option><option value="ne" data-wz-t="opNe"></option><option value="==" data-wz-t="opNumEq"></option><option value="!=" data-wz-t="opNumNe"></option><option value="<" data-wz-t="opLt"></option><option value="<=" data-wz-t="opLe"></option><option value=">" data-wz-t="opGt"></option><option value=">=" data-wz-t="opGe"></option></select>
      <label for="msw-wz-condValue1_3" data-wz-t="comparisonValue"></label><input id="msw-wz-condValue1_3" type="text" maxlength="80" autocomplete="off">
     </div>
     <p class="msw-wz-note" data-wz-t="actionWindowHint"></p><div class="msw-wz-inline"><div><label for="msw-wz-windowFrom1_3" data-wz-t="windowFrom"></label><input id="msw-wz-windowFrom1_3" type="time" ></div><div><label for="msw-wz-windowTo1_3" data-wz-t="windowTo"></label><input id="msw-wz-windowTo1_3" type="time" ></div></div>
     <label for="msw-wz-repeat1_3" data-wz-t="repeatCount"></label><input id="msw-wz-repeat1_3" type="number" min="0" max="5" step="1" value="0">
     <div data-wz="repeatbox1_3" hidden><label for="msw-wz-repeatInterval1_3" data-wz-t="repeatSeconds"></label><input id="msw-wz-repeatInterval1_3" type="number" min="10" max="3600" step="1" value="10"><label class="msw-wz-check"><input id="msw-wz-repeatCheck1_3" type="checkbox"><span data-wz-t="repeatCheck"></span></label><p class="msw-wz-note" data-wz-t="repeatHint"></p></div>
     <label class="msw-wz-check"><input id="msw-wz-stop1_3" type="checkbox"><span data-wz-t="stopFollowing"></span></label>
    </details>
   </div><div class="msw-wz-actions"><button type="button" class="msw-wz-smallbutton" data-wz="add1" data-wz-t="addAction"></button><button type="button" class="msw-wz-smallbutton" data-wz="remove1" data-wz-t="removeAction" hidden></button></div>
  </section>
  <section data-wz-page="3" hidden>

   <h3 data-wz-t="triggerTitle2"></h3>
   <label for="msw-wz-kind2" data-wz-t="kind"></label><select id="msw-wz-kind2"><option value="event" data-wz-t="kindEvent"></option><option value="time" data-wz-t="kindTime"></option><option value="both" data-wz-t="kindBoth"></option><option value="manual" data-wz-t="kindManual"></option></select>
   <p class="msw-wz-note" data-wz="manualHint2" data-wz-t="manualHint" hidden></p>
   <div data-wz="eventbox2">
    <label for="msw-wz-source2" data-wz-t="source"></label><select id="msw-wz-source2"></select>
    <label for="msw-wz-match2" data-wz-t="match"></label><select id="msw-wz-match2"><option value="exact" data-wz-t="exact"></option><option value="reading" data-wz-t="anyReading"></option></select>
    <div data-wz="exactbox2">
     <label for="msw-wz-observed2" data-wz-t="events"></label><select id="msw-wz-observed2"></select>
     <label for="msw-wz-readings2" data-wz-t="readings"></label><select id="msw-wz-readings2"></select>
     <label for="msw-wz-event2" data-wz-t="event"></label><input id="msw-wz-event2" type="text" maxlength="180" placeholder="state:on" autocomplete="off">
     <p class="msw-wz-note" data-wz-t="matchHint"></p>
    </div>
    <div data-wz="readingbox2" hidden><label for="msw-wz-reading2" data-wz-t="readingName"></label><select id="msw-wz-reading2"></select><p class="msw-wz-note" data-wz-t="anyHint"></p></div>
    <button type="button" class="msw-wz-smallbutton" data-wz="refresh2" data-wz-t="refresh"></button>
    <p class="msw-wz-note" data-wz-t="eventHint"></p>
   </div>
   <div data-wz="timebox2" hidden>
    <label for="msw-wz-schedule2" data-wz-t="schedule"></label><select id="msw-wz-schedule2"><option value="fixed" data-wz-t="fixed"></option><option value="interval" data-wz-t="intervalSchedule"></option><option value="random" data-wz-t="randomSchedule"></option></select>
    <div data-wz="fixedbox2">
     <label for="msw-wz-clock2" data-wz-t="clock"></label><input id="msw-wz-clock2" type="time" min="00:01" max="23:59" step="60">
     <details class="msw-wz-extra"><summary data-wz-t="moreTimes"></summary><div class="msw-wz-inline"><div><label for="msw-wz-clockExtra1_2" data-wz-t="clock2"></label><input id="msw-wz-clockExtra1_2" type="time" min="00:01" max="23:59"></div><div><label for="msw-wz-clockExtra2_2" data-wz-t="clock3"></label><input id="msw-wz-clockExtra2_2" type="time" min="00:01" max="23:59"></div></div></details>
    </div>
    <div data-wz="rangebox2" hidden><div class="msw-wz-inline"><div><label for="msw-wz-from2" data-wz-t="from"></label><input id="msw-wz-from2" type="time" min="00:01" max="23:59"></div><div><label for="msw-wz-to2" data-wz-t="to"></label><input id="msw-wz-to2" type="time" min="00:01" max="23:59"></div></div>
     <div data-wz="intervalbox2"><label for="msw-wz-interval2" data-wz-t="intervalMinutes"></label><input id="msw-wz-interval2" type="number" min="5" max="240" step="1" value="30"></div>
     <p class="msw-wz-note" data-wz-t="rangeHint"></p>
    </div>
    <label for="msw-wz-days2" data-wz-t="days"></label><select id="msw-wz-days2"><option value="daily" data-wz-t="daily"></option><option value="weekdays" data-wz-t="weekdays"></option><option value="weekend" data-wz-t="weekend"></option><option value="custom" data-wz-t="customDays"></option></select>
    <div class="msw-wz-weekdays" data-wz="customDays2" hidden>
    <label><input type="checkbox" value="1" data-wz-weekday="2"><span data-wz-t="day1"></span></label><label><input type="checkbox" value="2" data-wz-weekday="2"><span data-wz-t="day2"></span></label><label><input type="checkbox" value="3" data-wz-weekday="2"><span data-wz-t="day3"></span></label><label><input type="checkbox" value="4" data-wz-weekday="2"><span data-wz-t="day4"></span></label><label><input type="checkbox" value="5" data-wz-weekday="2"><span data-wz-t="day5"></span></label><label><input type="checkbox" value="6" data-wz-weekday="2"><span data-wz-t="day6"></span></label><label><input type="checkbox" value="7" data-wz-weekday="2"><span data-wz-t="day7"></span></label>
    </div>
    <p class="msw-wz-note" data-wz-t="timeHint"></p>
   </div>
  </section>
  <section data-wz-page="4" hidden>
<h3 data-wz-t="actionTitle2"></h3>
   <div class="msw-wz-action" data-wz="action2_1" >
    <h4 data-wz-t="action1"></h4>
    <label for="msw-wz-target2_1" data-wz-t="target"></label><select id="msw-wz-target2_1"></select>
    <label for="msw-wz-command2_1" data-wz-t="command"></label><select id="msw-wz-command2_1"></select>
    <div data-wz="argbox2_1" hidden><label for="msw-wz-arg2_1" data-wz-t="argument"></label><input id="msw-wz-arg2_1" type="text" maxlength="100" autocomplete="off">
    <select id="msw-wz-enum2_1" hidden data-wz-label="argument"></select><p class="msw-wz-note" data-wz="argHint2_1"></p></div>
    <details class="msw-wz-extra"><summary data-wz-t="actionOptions"></summary>
     <p class="msw-wz-note" data-wz-t="delayHint"></p>
     <label for="msw-wz-delay2_1" data-wz-t="delaySeconds"></label><input id="msw-wz-delay2_1" type="number" min="0" max="86400" step="1" value="0">
     <label for="msw-wz-check2_1" data-wz-t="checkCondition"></label><select id="msw-wz-check2_1"><option value="before" data-wz-t="checkBefore"></option><option value="both" data-wz-t="checkBoth"></option><option value="after" data-wz-t="checkAfter"></option></select>
     <label class="msw-wz-check"><input id="msw-wz-condEnabled2_1" type="checkbox"><span data-wz-t="conditionEnabled"></span></label>
     <div data-wz="condbox2_1" hidden>
      <label for="msw-wz-condDevice2_1" data-wz-t="condDevice"></label><select id="msw-wz-condDevice2_1"></select>
      <label for="msw-wz-condReading2_1" data-wz-t="readingName"></label><select id="msw-wz-condReading2_1"></select>
      <label for="msw-wz-condOp2_1" data-wz-t="comparison"></label><select id="msw-wz-condOp2_1"><option value="eq" data-wz-t="opEq"></option><option value="ne" data-wz-t="opNe"></option><option value="==" data-wz-t="opNumEq"></option><option value="!=" data-wz-t="opNumNe"></option><option value="<" data-wz-t="opLt"></option><option value="<=" data-wz-t="opLe"></option><option value=">" data-wz-t="opGt"></option><option value=">=" data-wz-t="opGe"></option></select>
      <label for="msw-wz-condValue2_1" data-wz-t="comparisonValue"></label><input id="msw-wz-condValue2_1" type="text" maxlength="80" autocomplete="off">
     </div>
     <p class="msw-wz-note" data-wz-t="actionWindowHint"></p><div class="msw-wz-inline"><div><label for="msw-wz-windowFrom2_1" data-wz-t="windowFrom"></label><input id="msw-wz-windowFrom2_1" type="time" ></div><div><label for="msw-wz-windowTo2_1" data-wz-t="windowTo"></label><input id="msw-wz-windowTo2_1" type="time" ></div></div>
     <label for="msw-wz-repeat2_1" data-wz-t="repeatCount"></label><input id="msw-wz-repeat2_1" type="number" min="0" max="5" step="1" value="0">
     <div data-wz="repeatbox2_1" hidden><label for="msw-wz-repeatInterval2_1" data-wz-t="repeatSeconds"></label><input id="msw-wz-repeatInterval2_1" type="number" min="10" max="3600" step="1" value="10"><label class="msw-wz-check"><input id="msw-wz-repeatCheck2_1" type="checkbox"><span data-wz-t="repeatCheck"></span></label><p class="msw-wz-note" data-wz-t="repeatHint"></p></div>
     <label class="msw-wz-check"><input id="msw-wz-stop2_1" type="checkbox"><span data-wz-t="stopFollowing"></span></label>
    </details>
   </div>
   <div class="msw-wz-action" data-wz="action2_2" hidden>
    <h4 data-wz-t="action2"></h4>
    <label for="msw-wz-target2_2" data-wz-t="target"></label><select id="msw-wz-target2_2"></select>
    <label for="msw-wz-command2_2" data-wz-t="command"></label><select id="msw-wz-command2_2"></select>
    <div data-wz="argbox2_2" hidden><label for="msw-wz-arg2_2" data-wz-t="argument"></label><input id="msw-wz-arg2_2" type="text" maxlength="100" autocomplete="off">
    <select id="msw-wz-enum2_2" hidden data-wz-label="argument"></select><p class="msw-wz-note" data-wz="argHint2_2"></p></div>
    <details class="msw-wz-extra"><summary data-wz-t="actionOptions"></summary>
     <p class="msw-wz-note" data-wz-t="delayHint"></p>
     <label for="msw-wz-delay2_2" data-wz-t="delaySeconds"></label><input id="msw-wz-delay2_2" type="number" min="0" max="86400" step="1" value="0">
     <label for="msw-wz-check2_2" data-wz-t="checkCondition"></label><select id="msw-wz-check2_2"><option value="before" data-wz-t="checkBefore"></option><option value="both" data-wz-t="checkBoth"></option><option value="after" data-wz-t="checkAfter"></option></select>
     <label class="msw-wz-check"><input id="msw-wz-condEnabled2_2" type="checkbox"><span data-wz-t="conditionEnabled"></span></label>
     <div data-wz="condbox2_2" hidden>
      <label for="msw-wz-condDevice2_2" data-wz-t="condDevice"></label><select id="msw-wz-condDevice2_2"></select>
      <label for="msw-wz-condReading2_2" data-wz-t="readingName"></label><select id="msw-wz-condReading2_2"></select>
      <label for="msw-wz-condOp2_2" data-wz-t="comparison"></label><select id="msw-wz-condOp2_2"><option value="eq" data-wz-t="opEq"></option><option value="ne" data-wz-t="opNe"></option><option value="==" data-wz-t="opNumEq"></option><option value="!=" data-wz-t="opNumNe"></option><option value="<" data-wz-t="opLt"></option><option value="<=" data-wz-t="opLe"></option><option value=">" data-wz-t="opGt"></option><option value=">=" data-wz-t="opGe"></option></select>
      <label for="msw-wz-condValue2_2" data-wz-t="comparisonValue"></label><input id="msw-wz-condValue2_2" type="text" maxlength="80" autocomplete="off">
     </div>
     <p class="msw-wz-note" data-wz-t="actionWindowHint"></p><div class="msw-wz-inline"><div><label for="msw-wz-windowFrom2_2" data-wz-t="windowFrom"></label><input id="msw-wz-windowFrom2_2" type="time" ></div><div><label for="msw-wz-windowTo2_2" data-wz-t="windowTo"></label><input id="msw-wz-windowTo2_2" type="time" ></div></div>
     <label for="msw-wz-repeat2_2" data-wz-t="repeatCount"></label><input id="msw-wz-repeat2_2" type="number" min="0" max="5" step="1" value="0">
     <div data-wz="repeatbox2_2" hidden><label for="msw-wz-repeatInterval2_2" data-wz-t="repeatSeconds"></label><input id="msw-wz-repeatInterval2_2" type="number" min="10" max="3600" step="1" value="10"><label class="msw-wz-check"><input id="msw-wz-repeatCheck2_2" type="checkbox"><span data-wz-t="repeatCheck"></span></label><p class="msw-wz-note" data-wz-t="repeatHint"></p></div>
     <label class="msw-wz-check"><input id="msw-wz-stop2_2" type="checkbox"><span data-wz-t="stopFollowing"></span></label>
    </details>
   </div>
   <div class="msw-wz-action" data-wz="action2_3" hidden>
    <h4 data-wz-t="action3"></h4>
    <label for="msw-wz-target2_3" data-wz-t="target"></label><select id="msw-wz-target2_3"></select>
    <label for="msw-wz-command2_3" data-wz-t="command"></label><select id="msw-wz-command2_3"></select>
    <div data-wz="argbox2_3" hidden><label for="msw-wz-arg2_3" data-wz-t="argument"></label><input id="msw-wz-arg2_3" type="text" maxlength="100" autocomplete="off">
    <select id="msw-wz-enum2_3" hidden data-wz-label="argument"></select><p class="msw-wz-note" data-wz="argHint2_3"></p></div>
    <details class="msw-wz-extra"><summary data-wz-t="actionOptions"></summary>
     <p class="msw-wz-note" data-wz-t="delayHint"></p>
     <label for="msw-wz-delay2_3" data-wz-t="delaySeconds"></label><input id="msw-wz-delay2_3" type="number" min="0" max="86400" step="1" value="0">
     <label for="msw-wz-check2_3" data-wz-t="checkCondition"></label><select id="msw-wz-check2_3"><option value="before" data-wz-t="checkBefore"></option><option value="both" data-wz-t="checkBoth"></option><option value="after" data-wz-t="checkAfter"></option></select>
     <label class="msw-wz-check"><input id="msw-wz-condEnabled2_3" type="checkbox"><span data-wz-t="conditionEnabled"></span></label>
     <div data-wz="condbox2_3" hidden>
      <label for="msw-wz-condDevice2_3" data-wz-t="condDevice"></label><select id="msw-wz-condDevice2_3"></select>
      <label for="msw-wz-condReading2_3" data-wz-t="readingName"></label><select id="msw-wz-condReading2_3"></select>
      <label for="msw-wz-condOp2_3" data-wz-t="comparison"></label><select id="msw-wz-condOp2_3"><option value="eq" data-wz-t="opEq"></option><option value="ne" data-wz-t="opNe"></option><option value="==" data-wz-t="opNumEq"></option><option value="!=" data-wz-t="opNumNe"></option><option value="<" data-wz-t="opLt"></option><option value="<=" data-wz-t="opLe"></option><option value=">" data-wz-t="opGt"></option><option value=">=" data-wz-t="opGe"></option></select>
      <label for="msw-wz-condValue2_3" data-wz-t="comparisonValue"></label><input id="msw-wz-condValue2_3" type="text" maxlength="80" autocomplete="off">
     </div>
     <p class="msw-wz-note" data-wz-t="actionWindowHint"></p><div class="msw-wz-inline"><div><label for="msw-wz-windowFrom2_3" data-wz-t="windowFrom"></label><input id="msw-wz-windowFrom2_3" type="time" ></div><div><label for="msw-wz-windowTo2_3" data-wz-t="windowTo"></label><input id="msw-wz-windowTo2_3" type="time" ></div></div>
     <label for="msw-wz-repeat2_3" data-wz-t="repeatCount"></label><input id="msw-wz-repeat2_3" type="number" min="0" max="5" step="1" value="0">
     <div data-wz="repeatbox2_3" hidden><label for="msw-wz-repeatInterval2_3" data-wz-t="repeatSeconds"></label><input id="msw-wz-repeatInterval2_3" type="number" min="10" max="3600" step="1" value="10"><label class="msw-wz-check"><input id="msw-wz-repeatCheck2_3" type="checkbox"><span data-wz-t="repeatCheck"></span></label><p class="msw-wz-note" data-wz-t="repeatHint"></p></div>
     <label class="msw-wz-check"><input id="msw-wz-stop2_3" type="checkbox"><span data-wz-t="stopFollowing"></span></label>
    </details>
   </div><div class="msw-wz-actions"><button type="button" class="msw-wz-smallbutton" data-wz="add2" data-wz-t="addAction"></button><button type="button" class="msw-wz-smallbutton" data-wz="remove2" data-wz-t="removeAction" hidden></button></div>
  </section>
  <section data-wz-page="5" hidden>
   <h3 data-wz-t="review"></h3>
   <div class="msw-wz-result" data-wz="review"></div>
   <p data-wz-t="safeHint"></p>
   <label class="msw-wz-confirm" data-wz="confirmbox" for="msw-wz-confirm">
    <input id="msw-wz-confirm" type="checkbox">
    <span data-wz-t="confirmReplace"></span>
   </label>
   <p class="msw-wz-note" data-wz="restricted" hidden data-wz-t="restricted"></p>
   <a class="msw-wz-open" data-wz="openDevice" hidden data-wz-t="openDevice"></a>
  </section>
  <!-- MSW_DEVICE_GENERATOR_V9_INLINE_IMPORT: created lazily, no old panel transferred at page load -->
  <dialog class="msw-wz-import-dialog" data-wz="importDialog" aria-label="" data-wz-label="importOptions">
   <div class="msw-wz-import-head"><h3 data-wz="importDialogTitle"></h3><button type="button" data-wz="importClose" data-wz-t="returnAssistant"></button></div>
   <nav class="msw-wz-import-tabs" data-wz="importTabs" data-wz-label="importOptions" hidden><button type="button" data-import-kind="at" data-wz-t="modernImportTabAt" aria-pressed="false"></button><button type="button" data-import-kind="notify" data-wz-t="modernImportTabNotify" aria-pressed="false"></button><button type="button" data-import-kind="config" data-wz-t="modernImportTabConfig" aria-pressed="false"></button></nav>
   <p class="msw-wz-import-switch-note" data-wz="importSwitchNote" data-wz-t="modernImportSwitchNotice" hidden></p>
   <p class="msw-wz-import-status" data-wz="importStatus" role="status" aria-live="polite"></p>
   <div data-wz="importFrameHost"></div>
  </dialog>
  <p class="msw-wz-error" data-wz="error" role="alert" hidden></p>
  <div class="msw-wz-actions">
   <button type="button" data-wz="cancel" data-wz-t="cancel"></button>
   <button type="button" data-wz="back" data-wz-t="back" hidden></button>
   <button type="button" class="msw-wz-primary" data-wz="next" data-wz-t="next"></button>
   <button type="button" class="msw-wz-primary" data-wz="create" data-wz-t="create" hidden></button>
  </div>
 </div>
</details>
<script>
(function(){
"use strict";
var root = document.getElementById("msw-device-generator");
if (!root) return;
var owner = root.getAttribute("data-owner");
var T = MSW_GENERATOR_TEXTS;
function els(name){return root.querySelector('[data-wz="'+name+'"]');}
function id(name){return root.querySelector("#msw-wz-"+name);}
root.querySelectorAll("[data-wz-t]").forEach(function(e){e.textContent=T[e.getAttribute("data-wz-t")];});
root.querySelectorAll("[data-wz-label]").forEach(function(e){e.setAttribute("aria-label",T[e.getAttribute("data-wz-label")]);});
id("name").value=owner;
var step=0,devices=[],count=[1,1],meta=[[{},{},{}],[{},{},{}]],preview=null,busy=false,created=false,poll=null,generation=0;
var eventRequest=[0,0],eventPending=[false,false],cmdRequest=[[0,0,0],[0,0,0]],condRequest=[[0,0,0],[0,0,0]];
function bid(n,k){return id(k+(n+1));}
function bel(n,k){return els(k+(n+1));}
function aid(n,j,k){return id(k+(n+1)+"_"+(j+1));}
function ael(n,j,k){return els(k+(n+1)+"_"+(j+1));}
function eachAction(fn){[0,1].forEach(function(n){[0,1,2].forEach(function(j){fn(n,j);});});}
function error(msg){var p=els("error"); p.textContent=msg||"";p.hidden=!msg;}
function request(cmd, cb){
  if(typeof FW_cmd!=="function" || typeof FW_root==="undefined"){cb(T.transportUnavailable);return;}
  var settled=false;
  var timer=setTimeout(function(){if(!settled){settled=true;cb(T.transportTimeout);}},12000);
  try{
    FW_cmd(FW_root+"?cmd="+encodeURIComponent(cmd)+"&XHR=1",function(data){
      if(settled)return;settled=true;clearTimeout(timer);cb(null,String(data==null?"":data).trim());
    });
  }catch(e){if(!settled){settled=true;clearTimeout(timer);cb(String(e));}}
}
function get(opt,arg,cb){
  request("get "+owner+" "+opt+(arg?" "+arg:""),function(err,data){
    if(err){cb(err);return;}
    try {var result=JSON.parse(data);if(result.error){cb(result.error);return;}cb(null,result);}
    catch(e){cb(data||T.invalidResponse);}
  });
}
function options(select,values,empty){
  var previous=select.value;
  select.replaceChildren(new Option(empty||T.choose,""));
  values.forEach(function(v){select.add(new Option(v,v));});
  if(values.indexOf(previous)!==-1) select.value=previous;
}
function updateCreate(){
  els("create").disabled=busy||!preview||!preview.canApply||!id("confirm").checked;
  els("confirmbox").hidden=!!preview&&!preview.canApply;
  els("restricted").hidden=!preview||!!preview.canApply;
}
function isDummy(){return id("mode").value==="Dummy";}
function updateMode(){
  els("modeHint").textContent=isDummy()?T.modeDummy:id("mode").value==="Full"?T.modeFull:T.modeNotify;
  if(step===0)show(0);
}
function setBusy(value){
  busy=value;
  ["next","back","cancel","importOpen","importWizardOpen"].forEach(function(n){var control=els(n);if(control)control.disabled=value;});
  updateCreate();
}
function triggerBranch(){return step===1?0:step===3?1:-1;}
var focusNodes=new Set(),focusObserver=null,focusFrame=0;
function refreshFocus(){
  focusFrame=0;
  if(!root.isConnected||!root.open){focusWizard(false);return;}
  var scope=root.closest("#content")||root.parentElement;
  var wanted=new Set(), node=root;
  while(node&&node!==scope){
    for(var sib=node.nextElementSibling;sib;sib=sib.nextElementSibling){
      if(!sib.matches("script,style,link,template"))wanted.add(sib);
    }
    node=node.parentElement;
  }
  focusNodes.forEach(function(el){if(!wanted.has(el))el.classList.remove("msw-wz-focus-hidden");});
  wanted.forEach(function(el){el.classList.add("msw-wz-focus-hidden");});
  focusNodes=wanted;
}
function focusWizard(open){
  if(!open){
    if(focusObserver){focusObserver.disconnect();focusObserver=null;}
    if(focusFrame){cancelAnimationFrame(focusFrame);focusFrame=0;}
    focusNodes.forEach(function(el){el.classList.remove("msw-wz-focus-hidden");});
    focusNodes.clear();return;
  }
  refreshFocus();
  if(!focusObserver&&typeof MutationObserver==="function"){
    focusObserver=new MutationObserver(function(){if(!focusFrame)focusFrame=requestAnimationFrame(refreshFocus);});
    focusObserver.observe(root.closest("#content")||root.parentElement,{childList:true,subtree:true});
  }
}
function hasEvent(n){return ["event","both"].indexOf(bid(n,"kind").value)>=0;}
function hasTime(n){return ["time","both"].indexOf(bid(n,"kind").value)>=0;}
function triggerBranch(){return step===1?0:step===3?1:-1;}
function monitorStop(){if(poll!==null){clearInterval(poll);poll=null;}eventRequest[0]++;eventRequest[1]++;}
function monitorStart(n){monitorStop();refreshEvents(n);poll=setInterval(function(){refreshEvents(n);},2500);}
function show(index){
  step=index;
  root.querySelectorAll("[data-wz-page]").forEach(function(e){e.hidden=Number(e.getAttribute("data-wz-page"))!==step;});
  var dummy=isDummy(), position=dummy?(step===5?1:0):step;
  root.querySelectorAll(".msw-wz-progress span").forEach(function(e,i){e.hidden=dummy&&i>=2;e.setAttribute("data-done",i<=position?"1":"0");});
  els("step").textContent=T.step+" "+(position+1)+" / "+(dummy?2:6);
  els("back").hidden=step===0||created;els("next").hidden=step===5||created;els("create").hidden=step!==5||created;updateCreate();
  var n=triggerBranch();
  if(n>=0&&root.open&&hasEvent(n))monitorStart(n);else monitorStop();
}
function showTrigger(n){
  bel(n,"eventbox").hidden=!hasEvent(n);bel(n,"timebox").hidden=!hasTime(n);
  bel(n,"manualHint").hidden=bid(n,"kind").value!=="manual";
  var exact=bid(n,"match").value==="exact";
  bel(n,"exactbox").hidden=!exact;bel(n,"readingbox").hidden=exact;
  var sch=bid(n,"schedule").value;
  bel(n,"fixedbox").hidden=sch!=="fixed";bel(n,"rangebox").hidden=sch==="fixed";bel(n,"intervalbox").hidden=sch!=="interval";
  bel(n,"customDays").hidden=bid(n,"days").value!=="custom";
}
function showActions(n){
  [0,1,2].forEach(function(j){ael(n,j,"action").hidden=j>=count[n];});
  bel(n,"add").hidden=count[n]>=3;bel(n,"remove").hidden=count[n]<=1;
}
function resetAction(n,j){
  cmdRequest[n][j]++;condRequest[n][j]++;meta[n][j]={};
  ["target","command","enum","condDevice","condReading"].forEach(function(k){options(aid(n,j,k),[]);});
  ["arg","condValue","windowFrom","windowTo"].forEach(function(k){aid(n,j,k).value="";});
  aid(n,j,"delay").value="0";aid(n,j,"repeat").value="0";aid(n,j,"repeatInterval").value="10";
  aid(n,j,"check").value="before";aid(n,j,"condOp").value="eq";
  ["condEnabled","repeatCheck","stop"].forEach(function(k){aid(n,j,k).checked=false;});
  ael(n,j,"condbox").hidden=true;ael(n,j,"repeatbox").hidden=true;ael(n,j,"argbox").hidden=true;
  ael(n,j,"action").querySelector("details").open=false;
}
function reset(){
  generation++;monitorStop();created=false;preview=null;count=[1,1];devices=[];
  root.querySelectorAll("details").forEach(function(d){d.open=false;});
  id("name").value=owner;id("mode").value="Notify";id("confirm").checked=false;
  updateMode();
  [0,1].forEach(function(n){
    bid(n,"kind").value="event";bid(n,"match").value="exact";bid(n,"days").value="daily";bid(n,"schedule").value="fixed";bid(n,"interval").value="30";
    ["event","clock","clockExtra1_","clockExtra2_","from","to"].forEach(function(k){bid(n,k).value="";});
    ["source","observed","readings","reading"].forEach(function(k){options(bid(n,k),[]);});
    root.querySelectorAll('[data-wz-weekday="'+(n+1)+'"]').forEach(function(c){c.checked=false;});
    showTrigger(n);showActions(n);
  });
  eachAction(resetAction);
  els("openDevice").hidden=true;els("review").textContent="";error("");setBusy(false);show(0);
}
function eventSource(n){return hasEvent(n)?bid(n,"source").value:"";}
function updateTargets(){
  var sources=[eventSource(0),eventSource(1)];
  var list=devices.filter(function(v){return v!==owner&&sources.indexOf(v)===-1&&v.indexOf("-")===-1;});
  eachAction(function(n,j){
    var t=aid(n,j,"target"),old=t.value;options(t,list);
    if(old!==t.value)updateCommands(n,j);
    options(aid(n,j,"condDevice"),devices.filter(function(d){return /^[A-Za-z0-9_.]{1,50}$/.test(d);}));
  });
}
function loadDevices(){
  var token=generation;setBusy(true);error("");
  get("generatorDevices","",function(err,result){
    if(token!==generation||!root.open)return;setBusy(false);
    if(err){error(T.requestError+err);return;}
    devices=result.devices||[];id("mode").value=["Full","Notify","Dummy"].indexOf(result.mode)>=0?result.mode:"Notify";updateMode();
    [0,1].forEach(function(n){options(bid(n,"source"),devices);});updateTargets();
  });
}
function refreshEvents(n){
  var source=bid(n,"source").value;
  if(!root.open||triggerBranch()!==n||!hasEvent(n)||!source||eventPending[n])return;
  var token=++eventRequest[n];eventPending[n]=true;
  get("generatorEvents",source,function(err,result){
    eventPending[n]=false;
    if(token!==eventRequest[n]||triggerBranch()!==n||!root.open||source!==bid(n,"source").value)return;
    if(err){error(T.requestError+err);return;}
    error("");options(bid(n,"observed"),result.events||[],(result.events||[]).length?T.choose:T.none);
    options(bid(n,"readings"),result.readings||[],(result.readings||[]).length?T.choose:T.none);
    options(bid(n,"reading"),result.readingNames||[]);
  });
}
function updateCommands(n,j){
  var target=aid(n,j,"target").value,token=++cmdRequest[n][j];meta[n][j]={};
  options(aid(n,j,"command"),[],target?T.loading:T.choose);updateArg(n,j);
  if(!target)return;
  get("generatorCommands",target,function(err,result){
    if(token!==cmdRequest[n][j]||!root.open||target!==aid(n,j,"target").value)return;
    if(err){options(aid(n,j,"command"),[],T.none);error(T.requestError+err);return;}
    error("");meta[n][j]=result.commands||{};var names=Object.keys(meta[n][j]).sort();
    options(aid(n,j,"command"),names,names.length?T.choose:T.noCommands);updateArg(n,j);
  });
}
function updateArg(n,j){
  var arg=aid(n,j,"arg"),en=aid(n,j,"enum"),spec=meta[n][j][aid(n,j,"command").value];
  arg.value="";arg.type="text";ael(n,j,"argHint").textContent="";
  ael(n,j,"argbox").hidden=!spec||spec.kind==="none";
  var isEnum=spec&&spec.kind==="enum";arg.hidden=!!isEnum;en.hidden=!isEnum;
  if(isEnum)options(en,spec.options);
  if(spec&&spec.kind==="slider"){
    arg.type="number";arg.min=spec.min;arg.max=spec.max;arg.step=spec.step;arg.value=spec.min;
    ael(n,j,"argHint").textContent=T.range+": "+spec.min+" – "+spec.max+" / "+spec.step;
  }else["min","max","step"].forEach(function(a){arg.removeAttribute(a);});
}
function conditionReadings(n,j){
  var dev=aid(n,j,"condDevice").value,token=++condRequest[n][j];options(aid(n,j,"condReading"),[],dev?T.loading:T.choose);
  if(!dev)return;
  get("generatorEvents",dev,function(err,result){
    if(token!==condRequest[n][j]||!root.open||dev!==aid(n,j,"condDevice").value)return;
    if(err){error(T.requestError+err);return;}
    options(aid(n,j,"condReading"),(result.readingNames||[]).filter(function(r){return /^[A-Za-z0-9_.]{1,50}$/.test(r);}));
  });
}
function days(n){
  var d=bid(n,"days").value;
  if(d!=="custom")return d;
  return Array.from(root.querySelectorAll('[data-wz-weekday="'+(n+1)+'"]:checked')).map(function(x){return x.value;}).join(",");
}
function action(n,j){
  var spec=meta[n][j][aid(n,j,"command").value];
  function value(k){return aid(n,j,k).value;}
  function checked(k){return aid(n,j,k).checked?"1":"0";}
  return {target:value("target"),cmd:value("command"),arg:spec&&spec.kind==="enum"?value("enum"):spec&&spec.kind!=="none"?value("arg").trim():"",
    delay:value("delay"),check:value("check"),repeat:value("repeat"),repeatInterval:value("repeatInterval"),repeatCheck:checked("repeatCheck"),stop:checked("stop"),
    windowFrom:value("windowFrom"),windowTo:value("windowTo"),condition:aid(n,j,"condEnabled").checked?{device:value("condDevice"),reading:value("condReading"),op:value("condOp"),value:value("condValue").trim()}:null};
}
function pair(n){
  var actions=[];for(var j=0;j<count[n];j++)actions.push(action(n,j));
  return {kind:bid(n,"kind").value,source:bid(n,"source").value,match:bid(n,"match").value,event:bid(n,"event").value.trim(),reading:bid(n,"reading").value,
    schedule:bid(n,"schedule").value,clocks:[bid(n,"clock").value,bid(n,"clockExtra1_").value,bid(n,"clockExtra2_").value].filter(Boolean),
    from:bid(n,"from").value,to:bid(n,"to").value,interval:bid(n,"interval").value,days:days(n),actions:actions};
}
function input(){if(isDummy())return {name:owner,mode:"Dummy",branches:[]};return {name:owner,mode:id("mode").value,branches:[pair(0),pair(1)]};}
function reviewDays(daylist){var known={"1,2,3,4,5,6,7":T.daily,"1,2,3,4,5":T.weekdays,"6,7":T.weekend};return known[daylist]||daylist.split(",").map(function(d){return T["day"+d]||d;}).join(", ");}
function reviewText(result){
  var header=T.name+": "+result.name+"\n"+T.mode+": "+result.mode+(" · "+T.disabled);
  if(result.mode==="Dummy")return header+"\n\n"+T.modeDummy;
  if(result.expert)header+="\n"+T.expertHint;
  return header+"\n\n"+result.branches.map(function(b,i){
    var label="CMD"+(i+1)+(result.mode==="Full"?(i===0?(" · "+T.fullOn):(" · "+T.fullOff)):"");
    if(b.event)label+="\n"+T.kindEvent+": "+b.event+(b.eventAny?": "+T.anyValue:"");
    if(b.schedule)label+="\n"+T.kindTime+": "+b.schedule+(b.scheduleType==="random"?" ("+T.random+")":b.scheduleType==="interval"?" "+T.minutesAbbr:"")+" · "+reviewDays(b.days);
    if(b.kind==="manual")label+="\n"+T.manual;
    return label+"\n"+b.actions.map(function(a,j){
      var x=(j+1)+". "+a.action;
      if(a.delay)x+=" · "+T.delayLabel+": "+a.delay+" "+T.seconds;
      if(a.condition)x+="\n   "+T.conditionLabel+": "+a.condition+(a.delay?" · "+T.checkLabel+": "+T[{delay0:"checkBefore",delay1:"checkBoth",delay2:"checkAfter"}[a.check]]:"");
      if(a.repeat)x+="\n   "+T.repeatLabel+": "+a.repeat+" / "+a.repeatInterval+" "+T.seconds+(a.repeatCheck==="1"?" · "+T.repeatCheckLabel:"");
      if(a.stop==="1")x+="\n   "+T.stopLabel;
      return x;
    }).join("\n");
  }).join("\n\n");
}
function hex(obj){
  return Array.from(new TextEncoder().encode(JSON.stringify(obj)),function(n){return n.toString(16).padStart(2,"0");}).join("");
}
function getPreview(cb){
  var token=generation, payload=hex(input());setBusy(true);error("");
  get("generatorPreview",payload,function(err,result){
    if(token!==generation||!root.open)return;
    setBusy(false);
    if(err){error(T.requestError+err);return;}
    if(result.name!==owner||!(/^[a-f0-9]{64}$/.test(result.fingerprint||""))||payload!==hex(input())){error(T.requestError+T.invalidConfiguration);return;}
    result.payload=payload;preview=result;id("confirm").checked=false;updateCreate();cb(result);
  });
}
var importFrame=null,importToken='',importSaving=false,importUncertain=false,importTimer=0,importReady=false;
var importDialog=els('importDialog'),importStatus=els('importStatus'),importChoice='';
var importTabs=els('importTabs'),importSwitchNote=els('importSwitchNote'),importOpener=els('importOpen');
function importMessage(msg){importStatus.textContent=msg||'';importStatus.hidden=!msg;}
function importSessionToken(){var bytes=new Uint8Array(16);if(window.crypto&&window.crypto.getRandomValues)window.crypto.getRandomValues(bytes);else for(var i=0;i<bytes.length;i++)bytes[i]=Math.floor(Math.random()*256);return Array.from(bytes,function(n){return n.toString(16).padStart(2,'0');}).join('');}
function closeImport(refresh,nextChoice){
  if(!importToken||importSaving)return;
  if(importUncertain&&!refresh){refresh=true;nextChoice='';}
  var token=importToken;clearTimeout(importTimer);importTimer=0;importMessage(T.importClosing);
  els('importClose').disabled=true;
  request('get '+owner+' generatorImportClose '+token,function(err,response){
    if(token!==importToken)return;
    if(err||response){importMessage(T.requestError+(err||response));els('importClose').disabled=false;return;}
    importToken='';importSaving=false;importUncertain=false;
    if(importFrame){importFrame.remove();importFrame=null;}
    if(nextChoice&&!refresh){openEmbeddedImport(nextChoice);return;}
    if(importDialog.open)importDialog.close();
    setBusy(false);if(importOpener)importOpener.focus();
    if(refresh)window.location.href=FW_root+'?detail='+encodeURIComponent(owner);
  });
}
els('importClose').addEventListener('click',function(){closeImport(false);});
importDialog.addEventListener('cancel',function(e){e.preventDefault();closeImport(false);});
window.addEventListener('pagehide',function(){if(importToken&&!importSaving){try{FW_cmd(FW_root+'?cmd='+encodeURIComponent('get '+owner+' generatorImportClose '+importToken)+'&XHR=1',function(){});}catch(e){}}});
window.addEventListener('message',function(e){
  var m=e.data;
  if(!importFrame||e.source!==importFrame.contentWindow||e.origin!==window.location.origin||!m||m.mswImport!==true||m.owner!==owner||m.token!==importToken)return;
  if(m.type==='ready'){importReady=true;clearTimeout(importTimer);importTimer=0;importMessage('');els('importClose').disabled=false;}
  else if(m.type==='size'){var n=Number(m.detail);if(Number.isFinite(n)){var chrome=importDialog.querySelector('.msw-wz-import-head').offsetHeight+(importTabs.hidden?0:importTabs.offsetHeight+14)+(importSwitchNote.hidden?0:importSwitchNote.offsetHeight+8)+(importStatus.hidden?0:importStatus.offsetHeight)+28;importFrame.style.height=Math.round(Math.max(140,Math.min(n,Math.max(140,window.innerHeight-chrome))))+'px';}}
  else if(m.type==='back'){closeImport(false);}
  else if(m.type==='error'){clearTimeout(importTimer);importMessage(String(m.detail||T.importFrameFailed));els('importClose').disabled=false;}
  else if(m.type==='saving'){importSaving=true;importMessage(T.importSaving);els('importClose').disabled=true;}
  else if(m.type==='saveError'){importSaving=false;importMessage(String(m.detail||T.invalidResponse));els('importClose').disabled=false;}
  else if(m.type==='uncertain'){importSaving=false;importUncertain=true;importMessage(T.importSaveUncertain);els('importClose').disabled=false;}
  else if(m.type==='saved'){importSaving=false;importMessage(T.importSaved);closeImport(true);}
});
function beginImport(choice,opener){
  if(busy)return;
  importOpener=opener;
  setBusy(true);error('');
  openEmbeddedImport(choice);
}
els('importOpen').addEventListener('click',function(){beginImport('at',this);});
if(els('importWizardOpen'))els('importWizardOpen').addEventListener('click',function(){beginImport('wizard',this);});
function openEmbeddedImport(choice){
  if(typeof importDialog.showModal!=='function'){setBusy(false);error(T.importDialogUnsupported);return;}
  var generationToken=generation,token=importSessionToken();
  request('get '+owner+' generatorImportOpen '+choice+' confirmed '+token,function(err,response){
    if(generationToken!==generation||!root.open)return;
    if(err||response){if(importDialog.open)importDialog.close();setBusy(false);error(T.requestError+(err||response));return;}
    importToken=token;importSaving=false;importUncertain=false;importReady=false;els('importClose').disabled=false;
    importChoice=choice;
    var polished=choice!=='wizard';
    importDialog.classList.toggle('msw-wz-import-modern',polished);
    importTabs.hidden=!polished;importSwitchNote.hidden=!polished;
    importTabs.querySelectorAll('button').forEach(function(b){b.setAttribute('aria-pressed',String(b.dataset.importKind===choice));});
    els('importDialogTitle').textContent=polished?T.modernImportTitle:T['import'+choice.charAt(0).toUpperCase()+choice.slice(1)];
    els('importClose').textContent=polished?'\u00d7':T.returnAssistant;els('importClose').setAttribute('aria-label',T.returnAssistant);
    importMessage(T.importLoading);if(!importDialog.open)importDialog.showModal();
    importFrame=document.createElement('iframe');importFrame.className='msw-wz-import-frame';importFrame.title=els('importDialogTitle').textContent;
    importFrame.addEventListener('load',function(){
      if(importToken!==token||!importReady)return;
      try{if(importFrame.contentDocument.getElementById('msw-import-frame-card'))return;}catch(e){}
      importSaving=false;importUncertain=true;importMessage(T.importSaveUncertain);els('importClose').disabled=false;
      importFrame.style.visibility='hidden';
    });
    importFrame.src=FW_root+'?detail='+encodeURIComponent(owner)+'&mswImport='+encodeURIComponent(token);
    els('importFrameHost').replaceChildren(importFrame);
    importTimer=setTimeout(function(){if(importToken===token){importMessage(T.importFrameFailed);els('importClose').disabled=false;}},25000);
  });
}
importTabs.querySelectorAll('button').forEach(function(b){b.addEventListener('click',function(){
  var next=b.dataset.importKind;
  if(!importReady||!importToken||importSaving||importUncertain||els('importClose').disabled||next===importChoice)return;
  closeImport(false,next);
});});
id("mode").addEventListener("change",updateMode);
id("confirm").addEventListener("change",updateCreate);
[0,1].forEach(function(n){
  bid(n,"kind").addEventListener("change",function(){showTrigger(n);updateTargets();if(hasEvent(n))monitorStart(n);else monitorStop();});
  ["match","schedule","days"].forEach(function(k){bid(n,k).addEventListener("change",function(){showTrigger(n);});});
  bid(n,"source").addEventListener("change",function(){
    eventRequest[n]++;bid(n,"event").value="";
    ["observed","readings","reading"].forEach(function(k){options(bid(n,k),[]);});
    updateTargets();refreshEvents(n);
  });
  ["observed","readings"].forEach(function(k){bid(n,k).addEventListener("change",function(){if(bid(n,k).value)bid(n,"event").value=bid(n,k).value;});});
  bel(n,"refresh").addEventListener("click",function(){refreshEvents(n);});
  bel(n,"add").addEventListener("click",function(){if(count[n]<3){count[n]++;showActions(n);}});
  bel(n,"remove").addEventListener("click",function(){if(count[n]>1){count[n]--;resetAction(n,count[n]);updateTargets();showActions(n);}});
});
eachAction(function(n,j){
  aid(n,j,"target").addEventListener("change",function(){updateCommands(n,j);});
  aid(n,j,"command").addEventListener("change",function(){updateArg(n,j);});
  aid(n,j,"condEnabled").addEventListener("change",function(){ael(n,j,"condbox").hidden=!aid(n,j,"condEnabled").checked;});
  aid(n,j,"condDevice").addEventListener("change",function(){conditionReadings(n,j);});
  aid(n,j,"repeat").addEventListener("input",function(){ael(n,j,"repeatbox").hidden=!(Number(aid(n,j,"repeat").value)>0);});
});
els("back").addEventListener("click",function(){if(!busy){preview=null;error("");show(isDummy()?0:Math.max(0,step-1));}});
els("cancel").addEventListener("click",function(){if(!busy){root.open=false;focusWizard(false);reset();}});
function validTrigger(n,p){
  if(hasEvent(n)){
    if(!p.source){error(T.invalidEvent);return false;}
    if(p.match==="reading"&&!p.reading){error(T.invalidReading);return false;}
    if(p.match==="exact"&&!(/^[A-Za-z0-9_.-]+:[A-Za-z0-9_.+ -]+$/.test(p.event))){error(T.invalidEvent);return false;}
  }
  if(hasTime(n)){
    if(!p.days){error(T.invalidDays);return false;}
    if(p.schedule==="fixed"){
      if(!p.clocks.length||p.clocks.some(function(t){return !t||t==="00:00";})){error(T.invalidTime);return false;}
    }else if(!p.from||!p.to||p.from==="00:00"||p.from>=p.to){error(T.invalidWindow);return false;}
  }
  return true;
}
function validActions(n,p){
  if(p.actions.some(function(a){return !a.target||!a.cmd;})){error(T.invalidAction);return false;}
  return true;
}
function reviewSetup(){
  getPreview(function(result){
    if(result.mode!==id("mode").value||!Array.isArray(result.branches)||result.branches.length!==(isDummy()?0:2)){error(T.requestError+T.invalidConfiguration);return;}
    els("review").textContent=reviewText(result);show(5);
  });
}
els("next").addEventListener("click",function(){
  if(busy)return;error("");
  if(step===0){if(isDummy()){reviewSetup();return;}show(1);return;}
  if(step===1||step===3){var n=step===1?0:1;if(!validTrigger(n,pair(n)))return;updateTargets();show(step+1);return;}
  if(step===2||step===4){
    var n=step===2?0:1;if(!validActions(n,pair(n)))return;
    if(step===2){if(!bid(1,"source").value&&eventSource(0))bid(1,"source").value=eventSource(0);show(3);return;}
    if(!validActions(0,pair(0))){show(2);return;}
    reviewSetup();
  }
});
els("create").addEventListener("click",function(){
  if(busy||created||!preview||!preview.canApply||!id("confirm").checked)return;
  // Apply exactly the preview the user confirmed, without silently taking
  // a new snapshot of a device that may have changed.
  var result=preview, token=generation;setBusy(true);error("");els("review").textContent=T.creating;
  request("set "+owner+" generatorApply "+result.payload+" "+result.fingerprint+" confirmed",function(err,response){
    if(token!==generation||!root.open)return;
    setBusy(false);
    if(err||response){error(T.requestError+(err||response));els("review").textContent=reviewText(result);return;}
    created=true;els("review").textContent=T.created+"\n"+reviewText(result);
    els("openDevice").href=FW_root+"?detail="+encodeURIComponent(result.name);els("openDevice").hidden=false;
    show(5);
    window.location.href=els("openDevice").href;
  });
});
root.querySelector("summary").addEventListener("click",function(e){if(busy)e.preventDefault();});
var previousOpen=false;
root.addEventListener("toggle",function(e){
  if(e.target!==root||root.open===previousOpen)return;
  previousOpen=root.open;
  focusWizard(root.open);
  if(root.open&&!created){reset();loadDevices();}
  else {monitorStop();if(!busy)reset();}
});
updateMode();show(0);
if(root.open){previousOpen=true;focusWizard(true);reset();loadDevices();}
})();
</script>
MSW_GENERATOR_HTML
    my $owner = MSwitch_Modern_Escape($name);
    my $lang = MSwitch_Modern_Escape(lc($language // 'EN'));
    my $texts = MSwitch_UI_WizardTexts($language);
    my $title = MSwitch_Modern_Escape($texts->{title});
    my $json = MSwitch_UI_Text_JSON($texts);
    # Replace placeholders in a single pass so even a device name or a
    # translated literal matching another placeholder is not replaced again.
    my $entry = <<'MSW_SIMPLE_IMPORT_ENTRY';
    <p class="msw-wz-note" data-wz-t="importWarning"></p>
    <div class="msw-wz-import-launch"><button type="button" data-wz="importOpen" data-wz-t="modernImportTitle"></button><button type="button" data-wz="importWizardOpen" data-wz-t="importWizard"></button></div>
MSW_SIMPLE_IMPORT_ENTRY
    my %values = (OWNER=>$owner, LANGUAGE=>$lang, TITLE=>$title, TEXTS=>$json,
        OPEN=>($manual?'open':''), IMPORT_ENTRY=>$entry);
    $html =~ s/MSW_GENERATOR_(OWNER|LANGUAGE|TITLE|TEXTS|OPEN|IMPORT_ENTRY)/$values{$1}/g;
    return $html;
}

# Nur Darstellungslogik, keine Aenderung von Readings, Befehlen oder Formularwerten.
sub MSwitch_Modern_Escape {
    my ($text) = @_;
    $text = '' if !defined $text;
    $text =~ s/&/&amp;/g;
    $text =~ s/</&lt;/g;
    $text =~ s/>/&gt;/g;
    $text =~ s/"/&quot;/g;
    $text =~ s/'/&#39;/g;
    return $text;
}

sub MSwitch_Modern_Trigger_Template {
    my ($original, $language) = @_;
    my $texts = MSwitch_UI_Texts($language);
    my $eventheading = MSwitch_Modern_Escape($texts->{event_heading});
    my $timehint = MSwitch_Modern_Escape($texts->{time_hint});
    my $conditionheading = MSwitch_Modern_Escape($texts->{condition_heading});
    my $template = <<'MSW_TRIGGER_HTML';
<table MS-HIDEDUMMY border='0' cellpadding='4' informid='hidedummy' class='block wide msw-modern-trigger-form' style='border-spacing:0px;'>
    <colgroup><col class='msw-trig-labelcol'><col><col class='msw-trig-helpcol'></colgroup>
    <tr class='msw-trig-heading'><td colspan='3'>MSW-EVENT-HEADING</td></tr>
    <tr class='even msw-trig-field'>
        <td><label for='trigdevnew'>trigger device</label></td>
        <td class='msw-trig-input'>MS-TRIGGER</td>
        <td class='msw-trig-help'>MS-HELPdevice</td>
    </tr>
    <tr class='even msw-trig-alert'><td colspan='3'>MS-Alert</td></tr>
    <tr class='even msw-trig-field'>
        <td><label for='searchstringtrigger'>search devices</label></td>
        <td class='msw-trig-input'><input id='searchstringtrigger' name='info' type='text' value='' onkeyup="searchtriggerdevice()"></td>
        <td class='msw-trig-help'></td>
    </tr>
    <tr MS-HIDEWHITELIST class='even msw-trig-field'>
        <td><label for='triggerwhite'>Trigger Device Global Whitelist</label></td>
        <td class='msw-trig-input'>MS-WHITELIST</td>
        <td class='msw-trig-help'>MS-HELPwhitelist</td>
    </tr>
    <tr class='msw-trig-heading msw-trig-divider'><td colspan='3'>trigger time <span class='msw-trig-hint'>MSW-TIME-HINT</span></td></tr>
    <tr MS-HIDEFULL class='even msw-trig-field'>
        <td><label for='timeon'>switch MSwitch on and execute CMD1 at</label></td>
        <td class='msw-trig-input'>MS-ONAND1</td>
        <td class='msw-trig-help'>MS-HELPtime</td>
    </tr>
    <tr MS-HIDEFULL class='even msw-trig-field'>
        <td><label for='timeoff'>switch MSwitch off and execute CMD2 at</label></td>
        <td class='msw-trig-input'>MS-ONAND2</td>
        <td class='msw-trig-help'>MS-HELPexecdmd</td>
    </tr>
    <tr class='even msw-trig-field'>
        <td><label for='timeononly'>execute CMD1 only</label></td>
        <td class='msw-trig-input'>MS-EXEC1</td>
        <td class='msw-trig-help'></td>
    </tr>
    <tr class='even msw-trig-field msw-trig-optional'>
        <td><label for='timeoffonly'>execute CMD2 only</label></td>
        <td class='msw-trig-input'>MS-EXEC2</td>
        <td class='msw-trig-help'></td>
    </tr>
    <tr class='even msw-trig-field msw-trig-optional'>
        <td><label for='timeonoffonly'>execute CMD1 and CMD2 only</label></td>
        <td class='msw-trig-input'>MS-EXECALL</td>
        <td class='msw-trig-help'></td>
    </tr>
    <tr class='msw-trig-heading msw-trig-divider'><td colspan='3'>MSW-CONDITION-HEADING</td></tr>
    <tr class='even msw-trig-field'>
        <td><label for='triggercondition'>MS-CONDTEXT</label></td>
        <td class='msw-trig-input'>MS-CONDITION MS-CHECKCONDITION</td>
        <td class='msw-trig-help'>MS-HELPcond</td>
    </tr>
    <tr class='even msw-trig-save'><td colspan='3'>MS-modify</td></tr>
</table>
MSW_TRIGGER_HTML
    $template =~ s/MSW-EVENT-HEADING/$eventheading/g;
    $template =~ s/MSW-TIME-HINT/$timehint/g;
    $template =~ s/MSW-CONDITION-HEADING/$conditionheading/g;
    # Kommentare und Uebersetzungstabellen der Originalvorlage bleiben erhalten.
    $original =~ s{<table MS-HIDEDUMMY\b.*?</table><br>}{$template}s;
    return $original;
}

sub MSwitch_Modern_Event_Template {
    my ($original) = @_;
    my $template = <<'MSW_EVENT_HTML';
<table border='0' cellpadding='2' class='block wide msw-modern-event-form' style='border-spacing:0px;'>
    <tr class='msw-evt-check'>
        <td class='msw-evt-help'>MS-HELP5</td>
        <td class='msw-evt-label'><label for='eventsave'>Save incomming events permanently</label></td>
        <td class='msw-evt-control'>MS-SAVEEVENT</td>
        <td class='msw-evt-unused'>&nbsp;</td>
    </tr>
    <tr class='msw-evt-check'>
        <td class='msw-evt-help'>MS-HELP7</td>
        <td class='msw-evt-label'><label for='eventmonitor'>event monitor</label></td>
        <td class='msw-evt-control'><input id="eventmonitor" name="eventmonitor" type="checkbox"></td>
        <td class='msw-evt-unused'>&nbsp;</td>
    </tr>
    <tr class='msw-evt-manual'>
        <td class='msw-evt-help'>MS-HELP6</td>
        <td class='msw-evt-label'><label for='add_event'>Add event manually</label></td>
        <td class='msw-evt-control'>MS-ADDEVENT</td>
        <td class='msw-evt-unused'>&nbsp;</td>
    </tr>
    <tr class='msw-evt-log'>
        <td id='log' colspan='1'></td>
        <td id='log1' colspan='1'></td>
        <td id='log2' colspan='1'></td>
        <td id='log3' colspan='1'></td>
    </tr>
    <tr class='msw-evt-footer'>
        <td colspan='4'><div class='msw-evt-test'>MS-TESTEVENT</div><div class='msw-evt-clear'>MS-MODLINE</div></td>
    </tr>
</table>
MSW_EVENT_HTML
    # Kommentare und Uebersetzungstabellen unveraendert lassen.
    $original =~ s{<table border='0' cellpadding='2' class='block wide'[^>]*>.*?</table>\s*<br>}{$template}s;
    return $original;
}

sub MSwitch_Modern_Triggerdetails_Template {
    my ($original, $name) = @_;
    my $template = <<'MSW_DETAIL_HTML';
<table border='0' cellpadding='2' class='block wide msw-modern-triggerdetail-form' style='border-spacing:0px;'>
    <tr MS-HIDE class='msw-td-field'>
        <td class='msw-td-help'>MS-HELP9</td>
        <td class='msw-td-action'><label for='trigon'>MS-CHANGETEXT</label></td>
        <td class='msw-td-source'>MS-TRIGGER</td>
        <td class='msw-td-control'>MS-ONCMD1TRIGGER</td>
    </tr>
    <tr MS-HIDE MS-HIDE1 class='msw-td-field'>
        <td class='msw-td-help'>MS-HELP8</td>
        <td class='msw-td-action'><label for='trigoff'>switch MSW-DEVICE-NAME off and execute cmd2</label></td>
        <td class='msw-td-source'>MS-TRIGGER</td>
        <td class='msw-td-control'>MS-OFFCMD2TRIGGER</td>
    </tr>
    <tr MS-HIDE1 class='msw-td-field'>
        <td class='msw-td-help'>MS-HELP10</td>
        <td class='msw-td-action'><label for='trigcmdon'>execute only cmd1</label></td>
        <td class='msw-td-source'>MS-TRIGGER</td>
        <td class='msw-td-control'>MS-CMD1TRIGGER</td>
    </tr>
    <tr MS-HIDE1 class='msw-td-field msw-td-optional'>
        <td class='msw-td-help'>MS-HELP11</td>
        <td class='msw-td-action'><label for='trigcmdoff'>execute only cmd2</label></td>
        <td class='msw-td-source'>MS-TRIGGER</td>
        <td class='msw-td-control'>MS-CMD2TRIGGER</td>
    </tr>
    <tr class='msw-td-footer'>
        <td colspan='4'>MS-MODLINE</td>
    </tr>
</table>
MSW_DETAIL_HTML
    $template =~ s/MSW-DEVICE-NAME/$name/g;
    $original =~ s{<table border='0' cellpadding='2' class='block wide'[^>]*>.*?</table>\s*<br>}{$template}s;
    return $original;
}

sub MSwitch_Modern_Devices_Template {
    my ($original, $language) = @_;
    my $texts = MSwitch_UI_Texts($language);
    my $add = MSwitch_Modern_Escape($texts->{devices_add});
    my $remove = MSwitch_Modern_Escape($texts->{devices_remove});
    my $template = <<'MSW_DEVICES_HTML';
MSW-DEVICE-TABLE
    <tr class='msw-dev-status'>
        <td colspan='5'>MS-HELP MS-SAVED</td>
    </tr>
    <tr class='msw-dev-tools'>
        <td class='msw-dev-search'>
            <label for='searchstring'>search devices</label>
            <input id='searchstring' name='info' type='text' value='' onkeyup="searchdevice()">
        </td>
        <td class='msw-dev-type'>
            <label for='modtype'>filter (TYPE)</label>
            <select name='' id='modtype' size='1' onchange="searchdevice()">
                <option selected>.*</option>
            </select>
        </td>
    </tr>
    <tr class='msw-dev-lists-row'><td colspan='5'><div class='msw-dev-lists'>
        <div class='msw-dev-list'>
            <label for='affected_second_devices'>available devices</label>
            MS-SECONDSELECT
        </div>
        <div class='msw-dev-transfer'>
            <label class='msw-dev-transfer-action'>
                <input name='info' type='button' value='>>' onclick="selectdevices('') " aria-label='MSW-DEV-ADD'>
                <span>MSW-DEV-ADD</span>
            </label>
            <label class='msw-dev-transfer-action'>
                <input name='info' type='button' value='<<' onclick="deletedevices('') " aria-label='MSW-DEV-REMOVE'>
                <span>MSW-DEV-REMOVE</span>
            </label>
        </div>
        <div class='msw-dev-list'>
            <label for='affected_third_devices'>selected devices</label>
            MS-THIRDSELECT
        </div>
    </div></td></tr>
    <tr class='msw-dev-footer'><td colspan='5'>MS-MOD-NEW</td></tr>
</table>
MSW_DEVICES_HTML
    $template =~ s/MSW-DEV-ADD/$add/g;
    $template =~ s/MSW-DEV-REMOVE/$remove/g;
    # Originales table-Tag (einschliesslich Sichtbarkeit im Dummy-Modus) uebernehmen.
    # Uebersetzungskommentare und Platzhalter werden wie zuvor verarbeitet.
    if ($original =~ m{(<table width='100%'[^>]*class='block wide'[^>]*>).*?</table>}s) {
        my $table = $1;
        $table =~ s/class='block wide'/class='block wide msw-modern-device-form'/;
        $template =~ s/MSW-DEVICE-TABLE/$table/;
        $original =~ s{<table width='100%'[^>]*class='block wide'[^>]*>.*?</table>}{$template}s;
    }
    return $original;
}

sub MSwitch_Modern_Branch_Template {
    my ($original) = @_;
    my $template = $original;
    # Originale TR-Namen, Reihenfolge, display-Attribute und Platzhalter beibehalten.
    return $original unless $template =~ s{<table border='0' class='block wide' name='' id='' nm='test1'}{<table border='0' class='block wide msw-branch-editor' name='' id='' nm='test1'};
    return $original unless ($template =~ s{<table border='0'>(\s*<tr>\s*<td rowspan='6'>CMD&nbsp;[12])}{<table border='0' class='msw-branch-cmd'>$1}g) == 2;
    return $original unless ($template =~ s{<td rowspan='6'>(CMD&nbsp;[12])(?:&nbsp;)+</td>}{<td rowspan='6' class='msw-branch-cmd-title'>$1</td>}g) == 2;
    for my $field (['onoff','command'], ['condition','cond'], ['execcmd','exit'], ['delay','time']) {
        my ($help,$class) = @$field;
        return $original unless ($template =~ s{<tr>(\s*<td>MS-HELP$help</td>)}{<tr class='msw-branch-$class'>$1}g) == 2;
    }
    return $original unless ($template =~ s{<tr>(\s*<td></td>\s*<td style='height: MS-cellhighdebug)}{<tr class='msw-branch-test'>$1}g) == 2;
    return $original unless ($template =~ s{<tr name='MS-AKTDEVICE-EDIT' style='display:none;'>(\s*<td colspan='3'><hr>)}{<tr name='MS-AKTDEVICE-EDIT' style='display:none;' class='msw-branch-divider'>$1}g) == 3;
    return $original unless $template =~ s{<tr name='MS-AKTDEVICE-EDIT' style='display:none;'>(\s*<td style='height: MS-cellhighexpert;'colspan='3' nowrap>MS-HELPrepeats)}{<tr name='MS-AKTDEVICE-EDIT' style='display:none;' class='msw-branch-repeat'>$1};
    $template =~ s{MS-IDSATZ&nbsp;MS-HELPpriority}{MS-IDSATZ MS-HELPpriority}; # Abstand ueber CSS-Gap
    $template =~ s{MS-HELPrepeats&nbsp;MS-REPEATset}{<div class='msw-branch-repeat-fields'>MS-HELPrepeats&nbsp;MS-REPEATset</div>};
    return $template;
}

sub MSwitch_Modern_Branch_Delay {
    my ($fragment,$texts) = @_;
    # Nur die fest erzeugten Grenzen der HTML-Fragmente verwenden. Keine Werte,
    # Attribute, Namen, Auswahloptionen oder Ereignisbehandler aendern.
    my $input = qr{<input\b(?:[^"'<>]|"[^"]*"|'[^']*')*>}s;
    return $fragment unless $fragment =~ m{\A(<select\b.*?</select>)($input)(?:&nbsp;&nbsp;readingname\(ident\):\s*($input))?\z}s;
    my ($mode,$time,$reading) = ($1,$2,$3);
    my $out = "<label class='msw-branch-field msw-branch-kind'><span>" . (MSwitch_Modern_Escape($texts->{timing_mode})) . "</span>$mode</label>";
    $out .= "<label class='msw-branch-field'><span>" . (MSwitch_Modern_Escape($texts->{timing_value})) . "</span>$time</label>";
    $out .= "<label class='msw-branch-field'><span>" . MSwitch_Modern_Escape($texts->{reading_ident}) . "</span>$reading</label>" if defined $reading;
    return $out;
}

sub MSwitch_Modern_Branch_Fields {
    my ($language,$meta,$set1,$set2,$cond1,$cond2,$exec1,$exec2,$delay1,$delay2,$repeat) = @_;
    my $texts = MSwitch_UI_Texts($language);
    # Gruppierte Labels machen die Felder auch beim Umbruch eindeutig zuordenbar.
    $meta =~ s{(priority:|displaysequence:|ID:|hide display:)\s*(<select\b.*?</select>)}{<label class='msw-branch-kv'><span>$1</span>$2</label>}gs;
    $meta =~ s{</label>&nbsp;}{</label>}g;
    my $cmdlabel = MSwitch_Modern_Escape($texts->{command_label});
    my $condlabel = MSwitch_Modern_Escape($texts->{condition_label});
    for ($set1,$set2) {
        # FreeCmd-Textareas sowie Widget-Zielzellen bleiben unveraendert.
        s{\A(<table width='100%' border ='0'><tr>\s*<td nowrap>\s*)&nbsp;Set\s*(?=<select)}{$1<span class='msw-branch-caption'>$cmdlabel</span>};
    }
    for ($cond1,$cond2) {
        s{\A&nbsp;condition:\s*}{<span class='msw-branch-caption'>$condlabel</span>};
    }
    for ($exec1,$exec2) {
        s{\A(<input\b.*?/>)(\s*execute and exit if applies)\z}{<label class='msw-branch-tick'>$1<span>$2</span></label>}s;
    }
    $delay1 = MSwitch_Modern_Branch_Delay($delay1,$texts);
    $delay2 = MSwitch_Modern_Branch_Delay($delay2,$texts);
    my $input = qr{<input\b(?:[^"'<>]|"[^"]*"|'[^']*')*>}s;
    if ($repeat =~ m{\ARepeats:\s*($input)\s*&nbsp;&nbsp;?\s*Repeatdelay in sec:\s*($input)\s*($input)(?:&nbsp;)?(with Cond-check)\z}s) {
        my ($count,$wait,$check,$caption) = ($1,$2,$3,$4);
        $repeat = "<label class='msw-branch-field'><span>Repeats:</span>$count</label>"
                . "<label class='msw-branch-field'><span>Repeatdelay in sec:</span>$wait</label>"
                . "<label class='msw-branch-tick'>$check<span>$caption</span></label>";
    }
    return ($meta,$set1,$set2,$cond1,$cond2,$exec1,$exec2,$delay1,$delay2,$repeat);
}

sub MSwitch_Modern_Debug_Log {
    my ($mode,$note,$lines,$clearlog,$clearwindow,$active,$live,$language) = @_;
    my $texts = MSwitch_UI_Texts($language);
    my $heading = MSwitch_Modern_Escape($texts->{log_heading});
    my $scroll = MSwitch_Modern_Escape($texts->{autoscroll});
    my $modetext = MSwitch_Modern_Escape($texts->{$mode eq '2' ? 'debug2' : 'debug3'});
    my $logtitle = MSwitch_Modern_Escape($texts->{log_delete});
    my $windowtitle = MSwitch_Modern_Escape($texts->{log_clear});
    $note = MSwitch_Modern_Escape($note);
    # Den Text des Logs unveraendert anzeigen (auch HTML-Sonderzeichen).
    $lines = MSwitch_Modern_Escape($lines);
    $clearlog = MSwitch_Modern_Escape($clearlog);
    $clearwindow = MSwitch_Modern_Escape($clearwindow);
    $live = MSwitch_Modern_Escape($live);
    $active = $active eq 'checked' ? 'checked' : '';
    # ID log bleibt absichtlich vor dem Ereignismonitor im DOM wie bisher.
    return <<"MSW_DEBUG_HTML";
<section class='msw-modern-section msw-modern-card msw-modern-debug-panel'>
    <details class='msw-modern-debug-details' data-msw-view-key='log'>
        <summary>$heading <span class='msw-debug-mode'>$modetext</span></summary>
        <div class='msw-debug-note'>$note</div>
        <div class='msw-debug-toolbar'>
            <div class='msw-debug-actions'>
                <input type="button" id="" value="$clearlog" onClick="clearlog();" title="$logtitle">
                <input type="button" id="" value="$clearwindow" onClick="clearlogwindow();" title="$windowtitle">
            </div>
            <div class='msw-debug-options'>
                <label class='msw-debug-toggle'><input id="autoscroll" name="autoscroll" type="checkbox" checked> <span>$scroll</span></label>
                <label class='msw-debug-toggle'><input id="activelog" name="activelogging" type="checkbox" $active> <span>$live</span></label>
            </div>
        </div>
        <textarea name="log" id="log" rows="5" cols="160" STYLE="font-family:Arial;font-size:9pt;" aria-label="$heading">$lines</textarea>
    </details>
</section>
MSW_DEBUG_HTML
}

sub MSwitch_Modern_Layout {
    my ($ret, $detailhtml, $hash, $language, $expertmode, $devicemode, $system_html, $module_view, $confdevice) = @_;
    $system_html = '' if !defined $system_html;
    my @parts = split /<!--MSW_MODERN_SPLIT:(?:trigger|event|distributor|triggerdetail|devices)-->/, $ret, -1;
    # Sollte eine HTML-Grenze fehlen, wird ohne Umbau die klassische Ansicht ausgegeben.
    # In diesem Fall auch die SystemExtensions an ihrer bisherigen Position belassen.
    if (!$module_view && @parts != 6) {
        $ret =~ s/<!--MSW_MODERN_SPLIT:[a-z]+-->//g;
        my $notice = '';
        if (IsDisabled($hash->{NAME})) {
            my $text = MSwitch_UI_Texts($language)->{OFFLINE} // 'Device is disabled';
            $notice = '<div role="status" style="color:#b91c1c;font-weight:bold">' . MSwitch_Modern_Escape($text) . '</div>';
        }
        return "$notice$system_html$ret<br>$detailhtml";
    }
    my $texts = MSwitch_UI_Texts($language);
    for my $fragment (@parts, $detailhtml) {
        $fragment =~ s{<input name='info' type='button' value='(?:\?|&#9432;)'(?: class='msw-context-help')? onclick="hilfe\('([a-z0-9_]+)'\)">(?:&nbsp;)?}{
            my $topic = $1;
            my $topic_label = $texts->{"help_topic_$topic"} // $topic;
            my $accessible = MSwitch_Modern_Escape(($texts->{js_help} // 'Help') . ' · ' . $topic_label);
            qq{<input name='info' type='button' value='&#9432;' class='msw-context-help' aria-label='$accessible' title='$accessible' onclick="hilfe('$topic')">};
        }ge;
    }
    my $name = $hash->{NAME};
    my $title = MSwitch_Modern_Escape(AttrVal($name, 'alias', $name));
    my $mode = MSwitch_Modern_Escape($devicemode);
    # Geraetename fuer native DeviceOverview und Wiederherstellung der Ansicht.
    my $modern_device = MSwitch_Modern_Escape($name);
    my $versiontext = MSwitch_Modern_Escape($version);
    my $modelabel = $expertmode eq '1' ? (MSwitch_Modern_Escape($texts->{expert})) : (MSwitch_Modern_Escape($texts->{normal}));
    my @tabs = (
        ['trigger', MSwitch_Modern_Escape($texts->{tab_trigger})],
        ['distributor', MSwitch_Modern_Escape($texts->{tab_distributor})],
        ['actions', MSwitch_Modern_Escape($texts->{tab_actions})]
    );
    my $modern_debug = AttrVal($name, 'MSwitch_Debug', 0);
    my $show_diagnosis = defined($modern_debug) && $modern_debug =~ /\A[0-9]+\z/ && $modern_debug > 0;
    push @tabs, ['diagnosis', MSwitch_Modern_Escape($texts->{tab_diagnosis})] if $show_diagnosis;
    my $html = <<'MSW_MODERN_CSS';
<style type="text/css">
#msw-modern-root {
 /* Vor dem JS-Themeabgleich die nativen Browser-/Umgebungsfarben nutzen. */
 --msw-bg:transparent; --msw-card:transparent; --msw-ink:currentColor; --msw-muted:currentColor;
 --msw-border:currentColor; --msw-accent:LinkText; --msw-soft:transparent;
 font-family:system-ui,-apple-system,BlinkMacSystemFont,"Segoe UI",sans-serif;
 color:var(--msw-ink); background:var(--msw-bg); padding:16px; border:1px solid var(--msw-border);
 border-radius:12px; box-sizing:border-box; font-size:14px; line-height:1.45; min-width:0;
}
/* Native Slider behalten das originale FHEMWEB-Boxmodell, auch nach dem Verschieben. */
#msw-modern-root *:where(:not(.msw-modern-native-overview .slider, .msw-modern-native-overview .slider *)) {box-sizing:border-box}
#msw-modern-root .msw-modern-header {display:flex;align-items:center;justify-content:space-between;gap:12px;flex-wrap:wrap;margin-bottom:12px}
#msw-modern-root .msw-modern-title {font-size:23px;font-weight:650;line-height:1.2}
#msw-modern-root .msw-modern-sub {font-size:12px;color:var(--msw-muted);margin-top:5px}
#msw-modern-root .msw-modern-header > div:first-child {flex:1 1 270px;min-width:0;overflow-wrap:anywhere}
#msw-modern-root .msw-header-tools {display:flex;align-items:stretch;justify-content:flex-end;gap:7px;flex:0 1 auto;max-width:100%;margin-left:auto}
#msw-modern-root .msw-header-config {
 appearance:none;box-sizing:border-box;min-height:44px;margin:0;border:1px solid var(--msw-border);border-radius:7px;
 font:inherit;line-height:1.2;background:var(--msw-card);color:var(--msw-ink);
}
#msw-modern-root .msw-header-config {display:flex;align-items:center;gap:9px;padding:7px 12px;text-align:left;cursor:pointer;min-width:0}
#msw-modern-root .msw-header-config.is-installed {background:var(--msw-soft);color:var(--msw-accent);border-color:var(--msw-border)}
#msw-modern-root .msw-header-config:hover {background:var(--msw-soft);border-color:var(--msw-accent)}
#msw-modern-root .msw-header-config:focus-visible {outline:2px solid var(--msw-accent);outline-offset:2px}
#msw-modern-root .msw-header-config-icon {font-size:24px;line-height:1;flex:0 0 auto}
#msw-modern-root .msw-header-config-text {display:flex;flex-direction:column;align-items:flex-start;gap:3px;min-width:0}
#msw-modern-root .msw-header-config-text strong {font-weight:650;font-size:13px}
#msw-modern-root .msw-header-config-text small {font-size:10px;font-weight:400;overflow-wrap:anywhere}
#msw-modern-root .msw-header-disabled {color:#b91c1c;background:#fef2f2;border:1px solid #fca5a5;border-radius:6px;padding:4px 8px;margin-top:7px;display:inline-block;font-size:12px;font-weight:650}
#msw-modern-root .msw-header-undo:disabled {opacity:.5;cursor:default}
@media (max-width:720px) {
 #msw-modern-root .msw-modern-header > div:first-child {flex:1 1 100%}
 #msw-modern-root .msw-header-tools {margin-left:0;justify-content:flex-start;max-width:100%}
 #msw-modern-root .msw-header-config {padding:6px 9px}
}
/* Die Anzeige folgt exakt der bestehenden mobilen CSS-Breakpoint-Grenze. */
#msw-modern-root .msw-mobile-help-notice {display:none;flex-basis:100%;font-size:12px;color:var(--msw-muted);padding:4px 0;}
@media (max-width:900px), (pointer:coarse) {#msw-modern-root .msw-mobile-help-notice {display:block}}
#msw-modern-root .msw-view-mobile {display:none!important}
#msw-modern-root .msw-view-desktop {display:inline}
@media (max-width:720px) {
 #msw-modern-root .msw-view-mobile {display:inline!important}
 #msw-modern-root .msw-view-desktop {display:none!important}
}
#msw-modern-root .msw-modern-stats {display:flex;flex-wrap:wrap;gap:8px;margin-bottom:14px}
#msw-modern-root .msw-modern-stat {background:var(--msw-card);border:1px solid var(--msw-border);border-radius:8px;padding:8px 13px;flex:1 1 115px;min-width:0}
#msw-modern-root .msw-modern-stat span {display:block;color:var(--msw-muted);font-size:12px}
#msw-modern-root .msw-modern-stat strong {font-size:20px;font-weight:650}
#msw-modern-root .msw-modern-tabs {display:flex;gap:5px;flex-wrap:wrap;padding:4px;background:var(--msw-card);border:1px solid var(--msw-border);border-radius:9px;margin-bottom:14px}
#msw-modern-root .msw-modern-tabs button {flex:1 1 auto;padding:9px 14px;border:1px solid transparent;border-radius:6px;color:var(--msw-muted);background:transparent;font:inherit;cursor:pointer}
#msw-modern-root .msw-modern-tabs button[aria-pressed="true"] {color:var(--msw-accent);background:var(--msw-soft);border-color:var(--msw-border);font-weight:600}
/* Sammelbutton: bewusst schmal und links vor den eigentlichen Ansichts-Tabs. */
#msw-modern-root .msw-modern-tabs button.msw-tab-lock-all {
 flex:0 0 auto;min-width:48px;display:inline-flex;flex-direction:column;
 align-items:center;justify-content:center;gap:4px;padding:4px 8px;
 margin-inline-end:3px;border-color:var(--msw-border);background:var(--msw-bg);
 font-size:11px;line-height:1.2;font-weight:500;user-select:none;
}
#msw-modern-root .msw-modern-tabs button.msw-tab-lock-all * {pointer-events:none}
#msw-modern-root .msw-modern-tabs button.msw-tab-lock-all:not([aria-pressed="true"]):hover {background:var(--msw-soft)}
#msw-modern-root .msw-modern-tabs button.msw-tab-lock-all[aria-pressed="true"] {
 color:var(--msw-card);background:var(--msw-accent);border-color:var(--msw-accent);
}
#msw-modern-root .msw-modern-tabs button.msw-tab-lock-all:focus-visible {outline:2px solid var(--msw-accent);outline-offset:1px}
#msw-modern-root .msw-modern-tabs button.msw-tab-lock-all:disabled {opacity:.55;cursor:default}
/* Gesperrte Tabs bleiben neben dem jeweils aktiven Bereich sichtbar. */
#msw-modern-root .msw-modern-tabs button[data-msw-tab] {position:relative;user-select:none;padding-inline:38px}
#msw-modern-root .msw-modern-tabs button[data-msw-tab][data-msw-locked="true"] {
 color:var(--msw-accent);background:var(--msw-soft);
 background:color-mix(in srgb,var(--msw-accent) 20%,var(--msw-card));
 border-color:var(--msw-accent);box-shadow:inset 0 0 0 1px var(--msw-accent);font-weight:650;
}
/* Kleiner, sprachneutraler Doppelklick-Hinweis. Das Schloss ist bewusst
   monochrom und liegt rechts, ohne die zentrierte Tab-Beschriftung zu verschieben. */
#msw-modern-root .msw-tab-lock-hint {
 position:absolute;inset-inline-end:9px;top:50%;transform:translateY(-50%);
 display:inline-flex;align-items:center;gap:4px;pointer-events:none;
 font-size:10px;font-weight:400;line-height:1;color:inherit;opacity:.60;
}
#msw-modern-root .msw-tab-lock-icon {
 position:relative;display:inline-block;width:10px;height:7px;
 margin-top:4px;border:1px solid currentColor;border-radius:2px;
}
#msw-modern-root .msw-tab-lock-icon::before {
 content:"";position:absolute;box-sizing:border-box;width:6px;height:5px;
 top:-5px;left:1px;border:1px solid currentColor;border-bottom:0;
 border-radius:4px 4px 0 0;transform-origin:right bottom;transform:rotate(25deg);
}
#msw-modern-root [data-msw-locked="true"] .msw-tab-lock-hint {opacity:.85}
#msw-modern-root [data-msw-locked="true"] .msw-tab-lock-icon::before {transform:none}
@media (max-width:480px) {
 #msw-modern-root .msw-modern-tabs button[data-msw-tab] {padding-inline:34px}
 #msw-modern-root .msw-tab-lock-hint {inset-inline-end:6px}
}
#msw-modern-root .msw-modern-tab-off,#msw-modern-root [data-msw-tab][hidden] {display:none!important}
#msw-modern-root .msw-modern-section {margin-bottom:10px;min-width:0}
#msw-modern-root .msw-modern-card {background:var(--msw-card);border:1px solid var(--msw-border);border-radius:9px;padding:12px;min-width:0;overflow-x:auto}
#msw-modern-root .msw-modern-section-title {font-size:15px;font-weight:650;margin:0 0 10px;color:var(--msw-ink)}
#msw-modern-root .msw-modern-heading-row {display:flex;align-items:center;justify-content:space-between;gap:8px;flex-wrap:wrap;margin-bottom:10px}
#msw-modern-root .msw-modern-heading-row .msw-modern-section-title {margin:0}
#msw-modern-root table.block {background:transparent;color:inherit;max-width:100%;border:0}
#msw-modern-root table.block tr.even,#msw-modern-root table.block tr.odd {background:transparent}
#msw-modern-root table.block > tbody > tr > td {padding:5px 6px}
#msw-modern-root input[type="button"],#msw-modern-root button.msw-modern-control {
 font:inherit;font-size:12px;line-height:1.3;border-radius:5px;border:1px solid var(--msw-border);
 background:var(--msw-card);color:var(--msw-ink);padding:5px 8px;cursor:pointer;
}
#msw-modern-root input[type="button"]:hover,#msw-modern-root button.msw-modern-control:hover {background:var(--msw-soft)}
#msw-modern-root #mswitch-id-filter input[type="button"][aria-pressed="true"] {
 background-color:var(--msw-soft)!important;
 background-color:color-mix(in srgb,currentColor 14%,var(--msw-card))!important;
}
#msw-modern-root input[type="button"]:disabled,#msw-modern-root button.msw-modern-control:disabled {opacity:.55;cursor:default}
#msw-modern-root input[type="text"],#msw-modern-root select,#msw-modern-root textarea {
 font:inherit;font-size:13px;border:1px solid var(--msw-border);border-radius:5px;padding:4px 6px;
 color:var(--msw-ink);background:var(--msw-card);max-width:100%;
}
/* zentrale Gestaltung aller Speicherbuttons.
   Eindeutige IDs bzw. formsubmit verwenden, unabhaengig von Sprache und Position.
   Auch die Speicherbuttons bei ungesicherten Aktionen behalten ihre Funktion,
   ihren Hinweistext und ihre bisherige Sichtbarkeitssteuerung. */
#msw-modern-root input[type="button"]:is(#aw_trig,#aw_md,#aw_dist,#aw_dev,#aw_new_dev,[onclick*="formsubmit("]) {
 background:var(--msw-accent)!important;color:var(--msw-card)!important;
 border-color:var(--msw-accent)!important;padding:8px 14px;font-weight:600;
 max-width:100%;
}
#msw-modern-root input[type="button"]:is(#aw_trig,#aw_md,#aw_dist,#aw_dev,#aw_new_dev,[onclick*="formsubmit("]):not(:disabled):hover {filter:brightness(.93)}
#msw-modern-root input[type="button"]:is(#aw_trig,#aw_md,#aw_dist,#aw_dev,#aw_new_dev,[onclick*="formsubmit("]):focus-visible {outline:2px solid var(--msw-accent);outline-offset:2px}
@media(max-width:720px) {
 #msw-modern-root input[type="button"]:is(#aw_trig,#aw_md,#aw_dist,#aw_dev,#aw_new_dev,[onclick*="formsubmit("]) {min-height:44px;font-size:14px;white-space:normal}
}
#msw-modern-root .msw-modern-actions {min-width:0}
#msw-modern-root .msw-modern-actions > div[t="1"][idnumber] {
 background:var(--msw-card);border:1px solid var(--msw-border);border-radius:9px;padding:10px;margin:0 0 9px;
 overflow-x:auto;min-width:0;
}
#msw-modern-root .msw-modern-actions > div[t="1"][idnumber] > table {width:100%;border-collapse:separate}
#msw-modern-root .msw-modern-actions > div[t="1"][idnumber] > table > tbody > tr:first-child {display:flex;flex-wrap:wrap;align-items:center;gap:5px;min-width:0}
#msw-modern-root .msw-modern-actions > div[t="1"][idnumber] > table > tbody > tr:first-child > td {white-space:normal!important;text-align:left;overflow-wrap:anywhere;min-width:0;max-width:100%;padding:4px 0}
#msw-modern-root .msw-modern-actions > div[t="1"][idnumber] > table > tbody > tr:first-child > td:first-child {flex:1 1 100%;font-size:15px;font-weight:600}
#msw-modern-root .msw-modern-actions > div[t="1"][idnumber] > table > tbody > tr:first-child > td:nth-child(2) {flex:1 1 auto}
#msw-modern-root .msw-modern-actions > div[t="1"][idnumber] > table > tbody > tr:first-child > td:nth-child(3) {flex:1 1 auto;font-size:12px;color:var(--msw-muted)}
#msw-modern-root .msw-modern-actions > div.msw-modern-card-ready:not(.msw-modern-expanded) > table > tbody > tr:first-child > td:nth-child(3) {display:none!important}
#msw-modern-root .msw-modern-id-badge {display:inline-block;margin-left:10px;padding:2px 8px;border:1px solid currentColor;border-radius:12px;font-size:12px;font-weight:600;white-space:nowrap;vertical-align:middle}
#msw-modern-root .msw-modern-actions tr[name$="-PLAIN"] > td > table {width:100%;table-layout:fixed;border-spacing:5px}
#msw-modern-root .msw-modern-actions tr[name$="-PLAIN"] > td > table > tbody {display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:7px}
#msw-modern-root .msw-modern-actions tr[name$="-PLAIN"] > td > table > tbody > tr {display:block;min-width:0}
#msw-modern-root .msw-modern-actions tr[name$="-PLAIN"] > td > table > tbody > tr > td {display:block;background:var(--msw-bg);padding:8px;border-radius:6px;white-space:pre-wrap;overflow-wrap:anywhere;font-size:13px}
#msw-modern-root .msw-modern-actions table[id="MSwitchDetails"] {background:var(--msw-card);border:1px solid var(--msw-border);border-radius:7px;margin-bottom:10px}
#msw-modern-root .msw-modern-device-details > summary,
#msw-modern-root .msw-modern-branch-details > summary,
#msw-modern-root .msw-modern-distributor-details > summary,
#msw-modern-root .msw-modern-trigger-details > summary {cursor:pointer;font-weight:650;color:var(--msw-accent);padding:5px 0}
#msw-modern-root .msw-modern-actions > div[t="1"][idnumber]:has(> table.msw-branch-editor) {container-type:inline-size;height:auto!important;max-height:none!important;overflow:visible!important;box-sizing:border-box}
#msw-modern-root .msw-branch-editor {width:100%;table-layout:fixed;max-width:100%}
#msw-modern-root .msw-modern-actions > div[t="1"][idnumber] > table.msw-branch-editor > tbody > tr:first-child > td:first-child {padding-bottom:6px;min-width:0}
#msw-modern-root .msw-modern-actions > div[t="1"][idnumber] > table.msw-branch-editor > tbody > tr:first-child > td:nth-child(2) {display:flex;align-items:center;gap:4px;flex-wrap:wrap;flex:1 1 340px}
#msw-modern-root .msw-modern-actions > div[t="1"][idnumber] > table.msw-branch-editor > tbody > tr:first-child > td:nth-child(3) {display:flex;align-items:center;justify-content:flex-start;gap:6px;flex-wrap:nowrap;flex:1 1 620px;min-width:0}
#msw-modern-root .msw-branch-editor .msw-branch-kv {display:flex;align-items:center;gap:4px;padding:4px 6px;border:1px solid var(--msw-border);border-radius:6px;background:var(--msw-bg);min-width:0;flex:0 1 auto;font-size:12px;color:var(--msw-muted)}
#msw-modern-root .msw-branch-editor .msw-branch-kv select {min-height:30px;min-width:42px;width:auto;flex:0 0 auto;background:var(--msw-card)}
#msw-modern-root .msw-branch-editor > tbody > tr[name$="-EDIT"] > td {min-width:0;max-width:100%;padding:0 3px;white-space:normal!important;overflow-wrap:anywhere}
/* Die alten Trennzeilen bleiben fuer showedit erhalten, nur die Linie entfaellt. */
#msw-modern-root .msw-branch-editor > tbody > tr.msw-branch-divider > td {padding:3px 0}
#msw-modern-root .msw-branch-editor .msw-branch-divider hr {margin:0;height:1px;border:0;background:transparent}
#msw-modern-root .msw-branch-editor .msw-branch-cmd {display:block;width:100%;max-width:100%;min-width:0;background:var(--msw-bg);border:1px solid var(--msw-border);border-radius:8px;padding:10px;border-spacing:0}
#msw-modern-root .msw-branch-editor .msw-branch-cmd > tbody {display:grid;gap:6px;min-width:0;width:100%}
#msw-modern-root .msw-branch-editor .msw-branch-cmd > tbody > tr {display:grid;grid-template-columns:auto minmax(0,1fr);gap:0 6px;align-items:center;min-width:0;max-width:100%}
#msw-modern-root .msw-branch-editor .msw-branch-cmd > tbody > tr:first-child {display:block}
#msw-modern-root .msw-branch-editor .msw-branch-cmd > tbody > tr > td {padding:0;white-space:normal!important;min-width:0;max-width:100%;vertical-align:middle;overflow-wrap:anywhere}
#msw-modern-root .msw-branch-editor .msw-branch-cmd > tbody > tr > td:nth-child(2) {width:100%!important;height:auto!important;min-width:0}
#msw-modern-root .msw-branch-editor .msw-branch-cmd > tbody > tr > td:first-child:empty {display:none}
#msw-modern-root .msw-branch-editor .msw-branch-cmd > tbody > tr:not(:first-child):has(>td:first-child:empty) {grid-template-columns:0 minmax(0,1fr);column-gap:0}
#msw-modern-root .msw-branch-editor .msw-branch-cmd > tbody > tr:not(:first-child):has(>td:first-child:empty) > td:nth-child(2) {grid-column:2}
#msw-modern-root .msw-branch-editor .msw-branch-cmd > tbody > tr > td:nth-child(n+3) {grid-column:2;min-width:0;max-width:100%}
#msw-modern-root .msw-branch-editor .msw-branch-cmd .msw-branch-cmd-title {display:block;padding:7px 10px;border-radius:5px;background:var(--msw-soft);color:var(--msw-accent);font-size:14px;font-weight:650;margin-bottom:3px}
#msw-modern-root .msw-branch-editor .msw-branch-caption,
#msw-modern-root .msw-branch-editor .msw-branch-field > span {display:block;font-size:12px;color:var(--msw-muted);font-weight:600;line-height:1.35;overflow-wrap:anywhere}
#msw-modern-root .msw-branch-editor .msw-branch-field {display:flex;flex:1 1 150px;flex-direction:column;gap:4px;min-width:0;max-width:100%;align-items:stretch}
#msw-modern-root .msw-branch-editor .msw-branch-field.msw-branch-kind {flex:2 1 300px}
#msw-modern-root .msw-branch-editor .msw-branch-cmd :is(input[type="text"],input[type=""],input:not([type]),select,textarea),
#msw-modern-root .msw-branch-editor .msw-branch-repeat :is(input[type="text"],select) {min-height:34px;max-width:100%;min-width:0;background:var(--msw-card);padding:6px 9px;border-radius:5px}
#msw-modern-root .msw-branch-editor .msw-branch-field :is(input,select) {width:100%!important;min-width:0;max-width:100%}
#msw-modern-root .msw-branch-editor .msw-branch-cmd textarea {width:100%!important;min-height:120px;resize:vertical;font-family:ui-monospace,SFMono-Regular,Consolas,monospace}
#msw-modern-root .msw-branch-editor .msw-branch-cond > td:nth-child(2) {display:flex;flex-direction:column;gap:4px}
#msw-modern-root .msw-branch-editor .msw-branch-cond input[type="text"] {width:100%!important}
#msw-modern-root .msw-branch-editor .msw-branch-time > td:nth-child(2),
#msw-modern-root .msw-branch-editor .msw-branch-test > td:nth-child(2) {display:flex;align-items:flex-end;flex-wrap:wrap;gap:6px}
#msw-modern-root .msw-branch-editor .msw-branch-test:not(:has(input:not([type="hidden"]):not([hidden]),select:not([hidden]),textarea:not([hidden]))) {display:none}
#msw-modern-root .msw-branch-editor .msw-branch-exit:not(:has(input[type="checkbox"]:not([hidden]))) {display:none}
#msw-modern-root .msw-branch-editor .msw-branch-tick {display:flex;align-items:center;gap:6px;min-width:0;max-width:100%;font-size:13px;font-weight:500;overflow-wrap:anywhere}
#msw-modern-root .msw-branch-editor input[type="checkbox"] {accent-color:var(--msw-accent);width:17px;height:17px;flex:0 0 auto;margin:3px 0}
/* Normale Device-Befehle: die Original-TDs fuer Text/Widget werden nicht ersetzt. */
#msw-modern-root .msw-branch-editor tr.msw-branch-command > td:nth-child(2) > table {display:block;width:100%;max-width:100%;min-width:0;border-spacing:0}
#msw-modern-root .msw-branch-editor tr.msw-branch-command > td:nth-child(2) > table > tbody {display:block;min-width:0;width:100%}
#msw-modern-root .msw-branch-editor tr.msw-branch-command > td:nth-child(2) > table > tbody > tr {display:flex;flex-wrap:wrap;align-items:flex-end;gap:6px;min-width:0}
#msw-modern-root .msw-branch-editor tr.msw-branch-command > td:nth-child(2) > table > tbody > tr > td {min-width:0;max-width:100%;width:auto!important;padding:0;white-space:normal!important;overflow-wrap:anywhere;flex:0 1 auto}
#msw-modern-root .msw-branch-editor tr.msw-branch-command > td:nth-child(2) > table > tbody > tr > td:first-child {display:flex;flex-direction:column;gap:4px;flex:0 1 220px}
#msw-modern-root .msw-branch-editor tr.msw-branch-command > td:nth-child(2) > table > tbody > tr > td:is([id$="_on_sel"],[id$="_off_sel"],[id$="_on_sel_widget"],[id$="_off_sel_widget"]):has(input:not([type="hidden"]):not([hidden]),select,textarea) {flex:1 1 200px}
#msw-modern-root .msw-branch-editor tr.msw-branch-command > td:nth-child(2) > table > tbody > tr > td :is(input[type="text"],select,textarea) {max-width:100%;min-width:0}
#msw-modern-root .msw-branch-editor .msw-branch-repeat-fields:has(input:not([type="hidden"]):not([hidden])) {display:flex;align-items:flex-end;gap:8px;flex-wrap:wrap;background:var(--msw-bg);border:1px solid var(--msw-border);border-radius:8px;padding:10px!important;height:auto!important}
#msw-modern-root .msw-branch-editor .msw-branch-repeat-fields:not(:has(input:not([type="hidden"]):not([hidden]))) {display:none}
#msw-modern-root .msw-branch-editor .msw-branch-repeat .msw-branch-field {flex:1 1 180px}
#msw-modern-root .msw-branch-editor .msw-branch-repeat .msw-branch-tick {flex:1 1 250px;min-height:34px}
#msw-modern-root .msw-branch-editor :is(input,select,textarea):focus-visible {outline:2px solid var(--msw-accent);outline-offset:1px}
@container (max-width:620px) {
 #msw-modern-root .msw-modern-actions > div[t="1"][idnumber] > table.msw-branch-editor > tbody > tr:first-child > td:nth-child(3) {justify-content:flex-start;flex-basis:100%}
 #msw-modern-root .msw-modern-actions > div[t="1"][idnumber] > table.msw-branch-editor > tbody > tr:first-child > td:nth-child(2) {flex-basis:100%}
 #msw-modern-root .msw-branch-editor .msw-branch-cmd {padding:8px}
 #msw-modern-root .msw-branch-editor .msw-branch-field,
 #msw-modern-root .msw-branch-editor .msw-branch-field.msw-branch-kind,
 #msw-modern-root .msw-branch-editor .msw-branch-repeat .msw-branch-field,
 #msw-modern-root .msw-branch-editor .msw-branch-repeat .msw-branch-tick {flex:1 1 100%}
 #msw-modern-root .msw-branch-editor .msw-branch-cmd :is(input[type="text"],input[type=""],input:not([type]),select,textarea),
 #msw-modern-root .msw-branch-editor .msw-branch-repeat :is(input[type="text"],select),
 #msw-modern-root .msw-branch-editor .msw-branch-kv select {font-size:16px;min-height:44px}
 #msw-modern-root .msw-branch-editor input[type="button"] {min-height:44px;max-width:100%;white-space:normal}
 #msw-modern-root .msw-branch-editor .msw-branch-tick {min-height:44px}
 #msw-modern-root .msw-branch-editor input[type="checkbox"] {width:22px;height:22px}
}
@media(max-width:720px) {
 #msw-modern-root .msw-modern-actions > div[t="1"][idnumber] > table.msw-branch-editor > tbody > tr:first-child > td:nth-child(3) {justify-content:flex-start;flex-basis:100%}
 #msw-modern-root .msw-modern-actions > div[t="1"][idnumber] > table.msw-branch-editor > tbody > tr:first-child > td:nth-child(2) {flex-basis:100%}
 #msw-modern-root .msw-branch-editor .msw-branch-field,
 #msw-modern-root .msw-branch-editor .msw-branch-field.msw-branch-kind,
 #msw-modern-root .msw-branch-editor .msw-branch-repeat .msw-branch-field,
 #msw-modern-root .msw-branch-editor .msw-branch-repeat .msw-branch-tick {flex:1 1 100%}
 #msw-modern-root .msw-branch-editor .msw-branch-cmd :is(input[type="text"],input[type=""],input:not([type]),select,textarea),
 #msw-modern-root .msw-branch-editor .msw-branch-repeat :is(input[type="text"],select),
 #msw-modern-root .msw-branch-editor .msw-branch-kv select {font-size:16px;min-height:44px}
 #msw-modern-root .msw-branch-editor input[type="button"] {min-height:44px;max-width:100%;white-space:normal}
 #msw-modern-root .msw-branch-editor .msw-branch-tick {min-height:44px}
 #msw-modern-root .msw-branch-editor input[type="checkbox"] {width:22px;height:22px}
}
#msw-modern-root .msw-branch-editor .msw-branch-kv > span {min-width:0;overflow-wrap:anywhere}
@container (max-width:560px) {
 #msw-modern-root .msw-modern-actions > div[t="1"][idnumber] > table.msw-branch-editor > tbody > tr:first-child > td:nth-child(3) {flex-basis:100%;flex-wrap:wrap}
 #msw-modern-root .msw-branch-editor .msw-branch-kv {flex:0 0 calc((100% - 6px)/2);max-width:calc((100% - 6px)/2);justify-content:space-between}
}
@container (max-width:300px) {
 #msw-modern-root .msw-branch-editor .msw-branch-kv {flex-basis:100%;max-width:100%}
}
@media(max-width:560px) {
 #msw-modern-root .msw-modern-actions > div[t="1"][idnumber] > table.msw-branch-editor > tbody > tr:first-child > td:nth-child(3) {flex-basis:100%;flex-wrap:wrap}
 #msw-modern-root .msw-branch-editor .msw-branch-kv {flex:0 0 calc((100% - 6px)/2);max-width:calc((100% - 6px)/2);justify-content:space-between}
}
@media(max-width:300px) {
 #msw-modern-root .msw-branch-editor .msw-branch-kv {flex-basis:100%;max-width:100%}
}
#msw-modern-root .msw-branch-editor button.msw-branch-title-toggle {
 display:inline-flex;align-items:baseline;gap:7px;max-width:100%;min-width:0;
 background:transparent;border:0;border-radius:4px;padding:4px 0;color:inherit;
 font:inherit;font-weight:650;text-align:left;cursor:pointer;vertical-align:middle;
}
#msw-modern-root .msw-branch-editor button.msw-branch-title-toggle::before {
 content:"";display:inline-block;width:0;height:0;flex:0 0 auto;
 border-top:4px solid transparent;border-bottom:4px solid transparent;border-left:6px solid var(--msw-accent);
 transform:translateY(-1px);
}
#msw-modern-root .msw-branch-editor button.msw-branch-title-toggle[aria-expanded="true"]::before {transform:translateY(-1px) rotate(90deg)}
#msw-modern-root .msw-branch-editor button.msw-branch-title-toggle > .mswitch-id-title {min-width:0;overflow-wrap:anywhere;white-space:normal}
#msw-modern-root .msw-branch-editor button.msw-branch-title-toggle:focus-visible {outline:2px solid var(--msw-accent);outline-offset:3px}
#msw-modern-root .msw-branch-editor button.msw-branch-title-toggle:disabled {opacity:.55;cursor:default}
#msw-modern-root .msw-branch-editor .msw-branch-title-ready .mswitch-id-title,
#msw-modern-root .msw-branch-editor .msw-branch-title-ready .msw-modern-id-badge {cursor:pointer}
/* Das Original bleibt im DOM und fuer alte JS-Abfragen/Click-Handler erreichbar. */
#msw-modern-root .msw-branch-editor input.msw-branch-edit-proxy {
 position:absolute!important;width:1px!important;height:1px!important;min-width:1px!important;min-height:1px!important;
 max-width:1px!important;max-height:1px!important;padding:0!important;margin:-1px!important;border:0!important;
 overflow:hidden!important;clip:rect(0,0,0,0)!important;clip-path:inset(50%)!important;opacity:0!important;pointer-events:none!important;
}
@container (max-width:620px) {
 #msw-modern-root .msw-branch-editor button.msw-branch-title-toggle {min-height:44px;align-items:center;padding:8px 0}
}
@media (max-width:720px) {
 #msw-modern-root .msw-branch-editor button.msw-branch-title-toggle {min-height:44px;align-items:center;padding:8px 0}
}
#msw-modern-root .msw-modern-debug-details,#msw-modern-root .msw-modern-statistics-details {min-width:0;max-width:100%;container-type:inline-size}
#msw-modern-root .msw-modern-debug-details > summary,#msw-modern-root .msw-modern-statistics-details > summary {cursor:pointer;font-weight:650;color:var(--msw-accent);padding:5px 0}
#msw-modern-root .msw-debug-mode {display:inline-block;vertical-align:middle;margin-left:6px;border:1px solid var(--msw-border);border-radius:12px;padding:2px 8px;background:var(--msw-soft);color:var(--msw-accent);font-size:12px;font-weight:600;white-space:nowrap}
#msw-modern-root .msw-debug-note {margin:5px 0 10px;color:var(--msw-muted);font-size:13px;overflow-wrap:anywhere;line-height:1.45}
#msw-modern-root .msw-debug-toolbar {display:flex;align-items:center;justify-content:space-between;gap:8px;flex-wrap:wrap;margin:0 0 9px;min-width:0}
#msw-modern-root .msw-debug-actions,#msw-modern-root .msw-debug-options {display:flex;align-items:center;gap:6px;flex-wrap:wrap;min-width:0}
#msw-modern-root .msw-debug-actions input[type="button"] {min-height:34px;padding:6px 10px;max-width:100%;white-space:normal}
#msw-modern-root .msw-debug-toggle {display:flex;align-items:center;gap:7px;min-height:34px;padding:5px 9px;border:1px solid var(--msw-border);border-radius:6px;background:var(--msw-bg);color:var(--msw-ink);font-size:13px;cursor:pointer;min-width:0}
#msw-modern-root .msw-debug-toggle input[type="checkbox"] {accent-color:var(--msw-accent);width:17px;height:17px;flex:0 0 auto;margin:0}
#msw-modern-root .msw-debug-toggle:has(input:checked) {background:var(--msw-soft)}
#msw-modern-root .msw-modern-debug-details textarea[id="log"] {
 display:block;width:100%!important;max-width:100%!important;min-width:0;min-height:180px;height:clamp(210px,38vh,400px);
 resize:vertical;padding:10px 12px;border:1px solid var(--msw-border);border-radius:6px;background:var(--msw-bg);color:var(--msw-ink);
 font-family:ui-monospace,SFMono-Regular,Consolas,"Liberation Mono",monospace!important;font-size:13px!important;line-height:1.5;white-space:pre-wrap;overflow-wrap:anywhere;tab-size:4;
}
#msw-modern-root .msw-modern-debug-details :is(input,textarea):focus-visible {outline:2px solid var(--msw-accent);outline-offset:1px}
@container (max-width:600px) {
 #msw-modern-root .msw-debug-actions,#msw-modern-root .msw-debug-options {display:grid;grid-template-columns:repeat(2,minmax(0,1fr));width:100%}
 #msw-modern-root .msw-debug-actions input[type="button"],#msw-modern-root .msw-debug-toggle {width:100%;min-height:44px;font-size:14px}
 #msw-modern-root .msw-debug-toggle {padding:5px 6px;overflow-wrap:anywhere}
 #msw-modern-root .msw-debug-toggle input[type="checkbox"] {width:22px;height:22px}
 #msw-modern-root .msw-modern-debug-details > summary,#msw-modern-root .msw-modern-statistics-details > summary {min-height:44px;padding:12px 0}
 #msw-modern-root .msw-modern-debug-details textarea[id="log"] {min-height:200px;height:clamp(210px,38vh,300px);font-size:14px!important;padding:8px}
 #msw-modern-root .msw-modern-debug-details textarea[id="log"]:focus {font-size:16px!important}
}
@media(max-width:720px) {
 #msw-modern-root .msw-debug-actions,#msw-modern-root .msw-debug-options {display:grid;grid-template-columns:repeat(2,minmax(0,1fr));width:100%}
 #msw-modern-root .msw-debug-actions input[type="button"],#msw-modern-root .msw-debug-toggle {width:100%;min-height:44px;font-size:14px}
 #msw-modern-root .msw-debug-toggle {padding:5px 6px;overflow-wrap:anywhere}
 #msw-modern-root .msw-debug-toggle input[type="checkbox"] {width:22px;height:22px}
 #msw-modern-root .msw-modern-debug-details > summary,#msw-modern-root .msw-modern-statistics-details > summary {min-height:44px;padding:12px 0}
 #msw-modern-root .msw-modern-debug-details textarea[id="log"] {min-height:200px;height:clamp(210px,38vh,300px);font-size:14px!important;padding:8px}
 #msw-modern-root .msw-modern-debug-details textarea[id="log"]:focus {font-size:16px!important}
}
#msw-modern-root .msw-modern-trigger-form {width:100%;max-width:980px;table-layout:fixed;margin:8px 0 0;border-spacing:0}
#msw-modern-root .msw-modern-trigger-form .msw-trig-helpcol {width:32px}
#msw-modern-root .msw-modern-trigger-form .msw-trig-labelcol {width:37%}
#msw-modern-root .msw-modern-trigger-form > tbody > tr > td {padding:5px 8px;vertical-align:middle;white-space:normal;overflow-wrap:anywhere}
#msw-modern-root .msw-modern-trigger-form .msw-trig-heading td {font-weight:650;font-size:14px;color:var(--msw-ink);padding:10px 8px;background:var(--msw-soft);border-radius:5px}
#msw-modern-root .msw-modern-trigger-form .msw-trig-divider td {border-top:8px solid var(--msw-card);background-clip:padding-box}
#msw-modern-root .msw-modern-trigger-form .msw-trig-hint {font-size:12px;font-weight:400;color:var(--msw-muted);margin-left:10px}
#msw-modern-root .msw-modern-trigger-form .msw-trig-input > br {display:none}
#msw-modern-root .msw-modern-trigger-form .msw-trig-input input[type="text"],
#msw-modern-root .msw-modern-trigger-form #trigdevnew {width:100%!important;min-width:0;max-width:100%;height:auto;min-height:32px;background:var(--msw-bg);padding:6px 9px}
#msw-modern-root .msw-modern-trigger-form #searchstringtrigger {max-width:320px}
#msw-modern-root .msw-modern-trigger-form input[onclick*="bigwindow"] {cursor:pointer}
#msw-modern-root .msw-modern-trigger-form input:focus-visible,
#msw-modern-root .msw-modern-trigger-form select:focus-visible {outline:2px solid var(--msw-accent);outline-offset:1px}
#msw-modern-root .msw-modern-trigger-form .msw-trig-alert td:empty {display:none}
#msw-modern-root .msw-modern-trigger-form .msw-trig-alert:has(td:empty),
#msw-modern-root .msw-modern-trigger-form .msw-trig-optional:not(:has(input)) {display:none}
#msw-modern-root .msw-modern-trigger-form .msw-trig-save td {padding-top:12px;text-align:right}
@media(max-width:720px) {
 #msw-modern-root .msw-modern-trigger-form colgroup {display:none}
 #msw-modern-root .msw-modern-trigger-form,#msw-modern-root .msw-modern-trigger-form > tbody {display:block;width:100%}
 #msw-modern-root .msw-modern-trigger-form > tbody > tr {display:block}
 #msw-modern-root .msw-modern-trigger-form > tbody > tr.msw-trig-field {display:grid;grid-template-columns:auto minmax(0,1fr);align-items:center}
 #msw-modern-root .msw-modern-trigger-form > tbody > tr > td {display:block}
 #msw-modern-root .msw-modern-trigger-form .msw-trig-input {grid-column:1/-1}
 #msw-modern-root .msw-modern-trigger-form .msw-trig-hint {display:block;margin-left:0}
 #msw-modern-root .msw-modern-trigger-form[style*="collapse"],#msw-modern-root .msw-modern-trigger-form tr[style*="collapse"] {display:none}
}
#msw-modern-root .msw-modern-event-form,
#msw-modern-root .msw-modern-triggerdetail-form {display:block;width:100%;max-width:980px;min-width:0;margin:8px 0 0;border-spacing:0}
#msw-modern-root .msw-modern-event-form > tbody,
#msw-modern-root .msw-modern-triggerdetail-form > tbody {display:block;width:100%;min-width:0}
#msw-modern-root .msw-modern-event-form > tbody > tr,
#msw-modern-root .msw-modern-triggerdetail-form > tbody > tr {display:grid;min-width:0;align-items:center;margin-bottom:6px}
#msw-modern-root .msw-modern-event-form > tbody > tr > td,
#msw-modern-root .msw-modern-triggerdetail-form > tbody > tr > td {display:block;min-width:0;max-width:100%;padding:5px 8px;white-space:normal;overflow-wrap:anywhere}
#msw-modern-root .msw-modern-event-form .msw-evt-check,
#msw-modern-root .msw-modern-event-form .msw-evt-manual {grid-template-columns:32px  minmax(0,37%) minmax(0,1fr);background:var(--msw-bg);border-radius:6px;min-height:42px}
#msw-modern-root .msw-modern-event-form .msw-evt-unused {display:none}
#msw-modern-root .msw-modern-event-form .msw-evt-label label {display:block;cursor:pointer}
#msw-modern-root .msw-modern-event-form .msw-evt-control {display:flex;align-items:center;gap:6px;flex-wrap:wrap}
#msw-modern-root .msw-modern-event-form .msw-evt-check input[type="checkbox"] {width:20px;height:20px;accent-color:var(--msw-accent);margin:0;cursor:pointer}
#msw-modern-root .msw-modern-event-form #add_event {flex:1 1 180px;width:100%;min-width:0;min-height:32px;background:var(--msw-card);padding:6px 9px}
#msw-modern-root .msw-modern-event-form #aw_addevent {flex:0 1 auto;color:var(--msw-accent);font-weight:600;min-height:32px}
/* Dynamische Legacy-Inhalte in log/log1/log2/log3
   unveraendert lassen und ausschliesslich die Darstellung zusammenfassen. */
#msw-modern-root .msw-modern-event-form .msw-evt-log {
 grid-template-columns:minmax(0,1fr);align-items:start;gap:6px;
 background:var(--msw-bg);border:1px solid var(--msw-border);border-radius:8px;
 padding:12px;margin:10px 0;min-width:0;
}
#msw-modern-root .msw-modern-event-form .msw-evt-log:not(:has(> td:not(:empty))) {display:none}
#msw-modern-root .msw-modern-event-form .msw-evt-log > td:empty {display:none}
#msw-modern-root .msw-modern-event-form .msw-evt-log > td {
 grid-column:1/-1;width:100%;min-width:0;max-width:100%;padding:0;
 overflow:auto;text-align:left;overflow-wrap:anywhere;font-weight:600;
 color:var(--msw-ink);
}
#msw-modern-root .msw-modern-event-form .msw-evt-log > td:has(textarea,select[size],select[multiple],pre) {font-weight:400}
#msw-modern-root .msw-modern-event-form .msw-evt-log :is(center,div,span):has(textarea,select[size],select[multiple]) {
 max-width:100%;min-width:0;text-align:left;
}
#msw-modern-root .msw-modern-event-form .msw-evt-log > td > :is(center,div):has(textarea,select[size],select[multiple]) {width:100%!important}
#msw-modern-root .msw-modern-event-form .msw-evt-log :is(textarea,select[multiple],select[size]:not([size="1"]):not([size="0"]),pre) {
 display:block;width:100%!important;max-width:100%!important;min-width:0!important;
 min-height:clamp(180px,30vh,300px)!important;max-height:70vh;
 margin:0;padding:10px 12px;box-sizing:border-box;overflow:auto;
 border:1px solid var(--msw-border)!important;border-radius:6px;
 color:var(--msw-ink)!important;background:var(--msw-card)!important;
 font:400 13px/1.5 ui-monospace,SFMono-Regular,Consolas,"Liberation Mono",monospace!important;
 text-align:left;
}
#msw-modern-root .msw-modern-event-form .msw-evt-log textarea {
 white-space:pre-wrap!important;overflow-wrap:anywhere;resize:vertical;
}
#msw-modern-root .msw-modern-event-form .msw-evt-log pre {white-space:pre-wrap;overflow-wrap:anywhere}
#msw-modern-root .msw-modern-event-form .msw-evt-log table {max-width:100%;white-space:normal}
#msw-modern-root .msw-modern-event-form .msw-evt-log :is(textarea,select):focus-visible {
 outline:2px solid var(--msw-accent);outline-offset:-2px;
}
#msw-modern-root .msw-modern-event-form .msw-evt-footer {grid-template-columns:minmax(0,1fr);margin:8px 0 0}
#msw-modern-root .msw-modern-event-form .msw-evt-footer > td {display:flex;flex-wrap:wrap;justify-content:space-between;align-items:center;gap:8px;padding:4px 0 0;border-top:0}
#msw-modern-root .msw-modern-event-form .msw-evt-test {display:flex;flex:1 1 auto;min-width:0;align-items:center;gap:6px;flex-wrap:wrap}
#msw-modern-root .msw-modern-event-form .msw-evt-test:empty {display:none}
#msw-modern-root .msw-modern-event-form #eventtest {flex:1 1 180px;min-width:0;max-width:100%;min-height:32px}
#msw-modern-root .msw-modern-event-form .msw-evt-clear {margin-left:auto}
#msw-modern-root .msw-modern-event-form #aw_md20 {border-color:var(--msw-border)}
#msw-modern-root .msw-modern-triggerdetail-form .msw-td-field {grid-template-columns:32px minmax(0,37%) minmax(0,1fr);grid-template-areas:"help action control" "help source control";gap:0;align-items:center;background:var(--msw-bg);border-radius:6px;border:1px solid var(--msw-border);padding:3px 0}
#msw-modern-root .msw-modern-triggerdetail-form .msw-td-help {grid-area:help}
#msw-modern-root .msw-modern-triggerdetail-form .msw-td-action {grid-area:action;font-weight:600;padding-bottom:0}
#msw-modern-root .msw-modern-triggerdetail-form .msw-td-source {grid-area:source;font-size:12px;color:var(--msw-muted);padding-top:0}
#msw-modern-root .msw-modern-triggerdetail-form .msw-td-control {grid-area:control;display:flex;flex-direction:column;gap:5px}
#msw-modern-root .msw-modern-triggerdetail-form .msw-td-control select,
#msw-modern-root .msw-modern-triggerdetail-form .msw-td-control input[readonly] {width:100%;min-width:0;max-width:100%;min-height:32px;background:var(--msw-card)!important;padding:6px 9px;border:1px solid var(--msw-border);border-radius:5px;color:var(--msw-ink)}
#msw-modern-root .msw-modern-triggerdetail-form .msw-td-control input[readonly] {font-size:12px;color:var(--msw-muted)}
#msw-modern-root .msw-modern-triggerdetail-form .msw-td-optional:not(:has(select)) {display:none}
#msw-modern-root .msw-modern-triggerdetail-form .msw-td-footer {grid-template-columns:minmax(0,1fr);margin:8px 0 0}
#msw-modern-root .msw-modern-triggerdetail-form .msw-td-footer td {padding:8px 0 0;text-align:right;border-top:1px solid var(--msw-border)}
#msw-modern-root .msw-modern-event-form input:focus-visible,
#msw-modern-root .msw-modern-event-form select:focus-visible,
#msw-modern-root .msw-modern-triggerdetail-form input:focus-visible,
#msw-modern-root .msw-modern-triggerdetail-form select:focus-visible {outline:2px solid var(--msw-accent);outline-offset:1px}
@media(max-width:720px) {
 #msw-modern-root .msw-modern-distributor-details,
 #msw-modern-root .msw-modern-trigger-details {min-width:0;max-width:100%}
 #msw-modern-root .msw-modern-distributor-details > summary,
 #msw-modern-root .msw-modern-trigger-details > summary {min-height:44px;padding:12px 0;line-height:20px}
 #msw-modern-root .msw-modern-trigger-details input[type="text"],
 #msw-modern-root .msw-modern-trigger-details input:not([type]),
 #msw-modern-root .msw-modern-trigger-details select {min-height:44px;font-size:16px;max-width:100%;min-width:0}
 #msw-modern-root .msw-modern-trigger-details input[type="button"] {min-height:44px;max-width:100%;font-size:14px}
 #msw-modern-root .msw-modern-trigger-details input.msw-context-help {min-width:40px;padding:4px}
 #msw-modern-root .msw-modern-trigger-form .msw-trig-input input[type="text"],
 #msw-modern-root .msw-modern-trigger-form #trigdevnew,
 #msw-modern-root .msw-modern-event-form #add_event,
 #msw-modern-root .msw-modern-event-form #eventtest {min-height:44px;font-size:16px}
 #msw-modern-root .msw-modern-event-form #aw_addevent {min-height:44px}
 #msw-modern-root .msw-modern-trigger-form #searchstringtrigger {max-width:100%}
 #msw-modern-root .msw-modern-trigger-form #aw_trig {width:100%}
 #msw-modern-root .msw-modern-event-form .msw-evt-check {grid-template-columns:auto minmax(0,1fr) 44px}
 #msw-modern-root .msw-modern-event-form .msw-evt-check .msw-evt-label label {min-height:44px;display:flex;align-items:center}
 #msw-modern-root .msw-modern-event-form .msw-evt-check input[type="checkbox"] {width:24px;height:24px}
 #msw-modern-root .msw-modern-event-form .msw-evt-manual {grid-template-columns:auto minmax(0,1fr)}
 #msw-modern-root .msw-modern-event-form .msw-evt-manual .msw-evt-control {grid-column:1/-1;flex-direction:column;align-items:stretch}
 #msw-modern-root .msw-modern-event-form #add_event,
 #msw-modern-root .msw-modern-event-form #aw_addevent {flex:0 0 auto;width:100%}
 #msw-modern-root .msw-modern-event-form .msw-evt-log {padding:8px}
 #msw-modern-root .msw-modern-event-form .msw-evt-log :is(textarea,select[multiple],select[size]:not([size="1"]):not([size="0"]),pre) {
  min-height:clamp(160px,35vh,260px)!important;padding:8px;
  font-size:14px!important;
 }
 #msw-modern-root .msw-modern-event-form .msw-evt-log textarea:focus {font-size:16px!important}
 #msw-modern-root .msw-modern-event-form .msw-evt-footer > td,
 #msw-modern-root .msw-modern-event-form .msw-evt-test {flex-direction:column;align-items:stretch}
 #msw-modern-root .msw-modern-event-form .msw-evt-test,
 #msw-modern-root .msw-modern-event-form #eventtest,
 #msw-modern-root .msw-modern-event-form .msw-evt-clear {flex:0 0 auto;width:100%;margin-left:0}
 #msw-modern-root .msw-modern-event-form #aw_md20,
 #msw-modern-root .msw-modern-event-form #aw_md2 {width:100%}
 #msw-modern-root .msw-modern-triggerdetail-form .msw-td-field {grid-template-columns:auto minmax(0,1fr);grid-template-areas:"help action" "help source" "control control";padding:6px 0}
 #msw-modern-root .msw-modern-triggerdetail-form .msw-td-control select {min-height:44px;font-size:16px}
 #msw-modern-root .msw-modern-triggerdetail-form #aw_md {width:100%}
}
/* Geraeteauswahl (auch als Fallback fuer die Originalvorlage) */
#msw-modern-root .msw-modern-device-details #affected_second_devices {width:min(440px,100%)!important;min-width:170px}
#msw-modern-root .msw-modern-device-details #affected_third_devices {min-width:170px}
#msw-modern-root .msw-modern-device-details {container-type:inline-size;min-width:0}
#msw-modern-root .msw-modern-device-form,
#msw-modern-root .msw-modern-device-form > tbody {display:block;width:100%;min-width:0}
#msw-modern-root .msw-modern-device-form {max-width:1100px;margin:6px 0 0;border-spacing:0}
#msw-modern-root .msw-modern-device-form[style*="collapse"] {display:none!important}
#msw-modern-root .msw-modern-device-form > tbody {display:grid;gap:10px}
#msw-modern-root .msw-modern-device-form > tbody > tr > td {padding:0;min-width:0;white-space:normal}
#msw-modern-root .msw-modern-device-form .msw-dev-status {display:block}
#msw-modern-root .msw-modern-device-form .msw-dev-status:not(:has(input)) {display:none}
#msw-modern-root .msw-modern-device-form .msw-dev-status td {display:flex;align-items:center;flex-wrap:wrap;gap:6px;padding:8px;background:var(--msw-bg);border-radius:6px}
#msw-modern-root .msw-modern-device-form .msw-dev-tools {display:grid;grid-template-columns:minmax(0,1fr) minmax(140px,30%);gap:10px;align-items:end}
#msw-modern-root .msw-modern-device-form .msw-dev-tools td {display:flex;flex-direction:column;gap:4px}
#msw-modern-root .msw-modern-device-form .msw-dev-tools label {font-size:12px;font-weight:600;color:var(--msw-muted)}
#msw-modern-root .msw-modern-device-form #searchstring,
#msw-modern-root .msw-modern-device-form #modtype {width:100%!important;min-width:0;max-width:100%;min-height:36px;background:var(--msw-bg);padding:7px 10px}
/* Single table cell prevents mobile FHEMWEB column hiding from affecting either list. */
#msw-modern-root .msw-modern-device-form .msw-dev-lists-row,
#msw-modern-root .msw-modern-device-form .msw-dev-lists-row > td {display:block!important;width:100%;min-width:0;box-sizing:border-box}
#msw-modern-root .msw-modern-device-form .msw-dev-lists {display:grid;grid-template-columns:minmax(0,1fr) auto minmax(0,1fr);gap:10px;align-items:stretch}
#msw-modern-root .msw-modern-device-form .msw-dev-list {display:flex!important;visibility:visible;min-width:0;box-sizing:border-box;flex-direction:column;gap:8px;border:1px solid var(--msw-border);border-radius:7px;background:var(--msw-bg);padding:10px}
#msw-modern-root .msw-modern-device-form .msw-dev-list > label {font-weight:650;font-size:14px;overflow-wrap:anywhere}
#msw-modern-root .msw-modern-device-form :is(#affected_second_devices,#affected_third_devices) {
 width:100%!important;min-width:0!important;max-width:100%;height:clamp(180px,25vh,260px)!important;
 background:var(--msw-card);color:var(--msw-ink);padding:5px;border:1px solid var(--msw-border);border-radius:5px;font-size:13px;
}
#msw-modern-root .msw-modern-device-form :is(#affected_second_devices,#affected_third_devices) option {padding:5px 6px;line-height:1.35}
#msw-modern-root .msw-modern-device-form .msw-dev-transfer {display:flex;flex-direction:column;justify-content:center;gap:8px;min-width:0}
#msw-modern-root .msw-modern-device-form .msw-dev-transfer-action {display:flex;align-items:center;gap:4px;min-height:40px;padding:4px 8px;border:1px solid var(--msw-border);border-radius:6px;background:var(--msw-card);color:var(--msw-accent);cursor:pointer;font-size:12px;font-weight:600;white-space:normal}
#msw-modern-root .msw-modern-device-form .msw-dev-transfer-action input {padding:4px;border:0;background:transparent;color:inherit;font-weight:650;flex:0 0 auto;min-height:30px}
#msw-modern-root .msw-modern-device-form .msw-dev-transfer-action:hover {background:var(--msw-soft)}
#msw-modern-root .msw-modern-device-form .msw-dev-transfer-action:focus-within,
#msw-modern-root .msw-modern-device-form :is(input,select):focus-visible {outline:2px solid var(--msw-accent);outline-offset:1px}
#msw-modern-root .msw-modern-device-form .msw-dev-footer {display:block;margin-top:2px}
#msw-modern-root .msw-modern-device-form .msw-dev-footer td {display:flex;justify-content:flex-end;align-items:center;border-top:1px solid var(--msw-border);padding:10px 0 0}
/* An die Breite des FHEMWEB-Inhalts statt nur an das Browserfenster anpassen. */
@container (max-width:620px) {
 #msw-modern-root .msw-modern-device-form .msw-dev-tools,
 #msw-modern-root .msw-modern-device-form .msw-dev-lists {grid-template-columns:minmax(0,1fr)}
 #msw-modern-root .msw-modern-device-form .msw-dev-transfer {display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:6px}
 #msw-modern-root .msw-modern-device-form .msw-dev-transfer-action {justify-content:center;min-height:44px;overflow-wrap:anywhere;padding:4px}
 #msw-modern-root .msw-modern-device-form :is(#searchstring,#modtype) {min-height:44px;font-size:16px}
 #msw-modern-root .msw-modern-device-form :is(#affected_second_devices,#affected_third_devices) {height:185px!important;font-size:16px}
 #msw-modern-root .msw-modern-device-form .msw-dev-footer :is(#aw_dev,#aw_new_dev) {width:100%;min-height:44px}
}
/* Fallback fuer Browser ohne Container Queries. */
@media(max-width:720px) {
 #msw-modern-root .msw-modern-device-form .msw-dev-tools,
 #msw-modern-root .msw-modern-device-form .msw-dev-lists {grid-template-columns:minmax(0,1fr)}
 #msw-modern-root .msw-modern-device-form .msw-dev-transfer {display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:6px}
 #msw-modern-root .msw-modern-device-form .msw-dev-transfer-action {justify-content:center;min-height:44px;overflow-wrap:anywhere;padding:4px}
 #msw-modern-root .msw-modern-device-form :is(#searchstring,#modtype) {min-height:44px;font-size:16px}
 #msw-modern-root .msw-modern-device-form :is(#affected_second_devices,#affected_third_devices) {height:185px!important;font-size:16px}
 #msw-modern-root .msw-modern-device-form .msw-dev-footer :is(#aw_dev,#aw_new_dev) {width:100%;min-height:44px}
}
#msw-modern-root .msw-modern-route {margin-left:4px;white-space:nowrap;color:var(--msw-accent)!important}
#msw-modern-root .msw-modern-diagnostic {display:grid;grid-template-columns:minmax(100px,160px) minmax(0,1fr);gap:8px 12px}
#msw-modern-root .msw-modern-diagnostic dt {color:var(--msw-muted)}
#msw-modern-root .msw-modern-diagnostic dd {margin:0;overflow-wrap:anywhere}
/* Diagnose: native Statistikausgabe im Kartenlayout, keine globalen Styles. */
#msw-modern-root .msw-modern-statistics-content {overflow-x:auto;min-width:0}
#msw-modern-root .msw-modern-statistics-content table {border-collapse:collapse;max-width:100%;font-size:inherit;color:inherit;background:transparent}
#msw-modern-root .msw-modern-statistics-content td {padding:4px 8px 4px 0;vertical-align:middle;overflow-wrap:anywhere}
#msw-modern-root .msw-modern-statistics-content tr:hover {background:var(--msw-soft)}
#msw-modern-root .msw-modern-statistics-content hr {border:0;border-top:1px solid var(--msw-border);margin:7px 0}
#msw-modern-root .msw-modern-statistics-content select {max-width:min(100%,480px);width:100%;min-width:0}
#msw-modern-root .msw-modern-statistics-content [role='status'] {color:var(--msw-muted)}
#msw-modern-root .msw-modern-dirty {color:var(--msw-muted);font-size:12px;font-weight:400;margin-left:10px}
@media(max-width:720px) {
 #msw-modern-root {padding:9px}
 #msw-modern-root .msw-modern-actions tr[name$="-PLAIN"] > td > table > tbody {grid-template-columns:minmax(0,1fr)}
 #msw-modern-root .msw-modern-actions > div[t="1"][idnumber] > table > tbody > tr:first-child > td {flex:1 1 100%}
}
/* volle Kopfzeilenbreite und FHEM-Style-Flaechen.
   Ein Flex-TR in einer nativen, dreispaltigen Tabelle erzeugt eine anonyme
   Tabellenzelle und kann deshalb auf ein Drittel der Breite schrumpfen.
   Nur die Darstellung der vorhandenen Zeilen/Zellen aendern, DOM/Namen bleiben gleich. */
#msw-modern-root .msw-modern-actions > div[t="1"][idnumber] > table.msw-branch-editor,
#msw-modern-root .msw-modern-actions > div[t="1"][idnumber] > table.msw-branch-editor > tbody {
 display:block;width:100%;max-width:100%;min-width:0;
}
#msw-modern-root .msw-modern-actions > div[t="1"][idnumber] > table.msw-branch-editor > tbody > tr {
 display:block;width:100%;max-width:100%;min-width:0;
}
/* Das alte Javascript kann beim Aufklappen display:table-row explizit setzen.
   Nur diesen sichtbaren Zustand umsetzen. Inline display:none niemals uebergehen. */
#msw-modern-root .msw-modern-actions > div[t="1"][idnumber] > table.msw-branch-editor > tbody > tr:not(:first-child):is([style*="display:table-row" i],[style*="display: table-row" i]) {display:block!important}
#msw-modern-root .msw-modern-actions > div[t="1"][idnumber] > table.msw-branch-editor > tbody > tr[hidden] {display:none!important}
#msw-modern-root .msw-modern-actions > div[t="1"][idnumber] > table.msw-branch-editor > tbody > tr > td {
 display:block;width:100%;max-width:100%;min-width:0;
}
#msw-modern-root .msw-modern-actions > div[t="1"][idnumber] > table.msw-branch-editor > tbody > tr:first-child {
 display:flex;flex-wrap:wrap;align-items:center;width:100%;gap:5px;
}
#msw-modern-root .msw-modern-actions > div[t="1"][idnumber] > table.msw-branch-editor > tbody > tr:first-child > td:first-child {flex:1 1 100%;width:100%}
#msw-modern-root .msw-modern-actions > div[t="1"][idnumber] > table.msw-branch-editor > tbody > tr:first-child > td:nth-child(2) {display:flex;flex:0 1 auto;width:auto;max-width:100%}
#msw-modern-root .msw-modern-actions > div[t="1"][idnumber] > table.msw-branch-editor > tbody > tr:first-child > td:nth-child(3) {
 display:flex;flex:1 1 650px;width:auto;max-width:100%;justify-content:flex-start;flex-wrap:wrap;gap:6px;min-width:0;
}
#msw-modern-root .msw-branch-editor .msw-branch-kv {flex:0 0 auto;max-width:100%;white-space:nowrap;overflow-wrap:normal;word-break:normal}
#msw-modern-root .msw-branch-editor .msw-branch-kv > span {flex:0 0 auto;min-width:0;white-space:nowrap;overflow-wrap:normal;word-break:normal}
/* Bei schmalem Inhalt zwei gleichmaessige Reihen mit Label oberhalb des Selektors.
   Dadurch entstehen keine senkrechten, buchstabenweise umgebrochenen Texte. */
@container (max-width:620px) {
 #msw-modern-root .msw-modern-actions > div[t="1"][idnumber] > table.msw-branch-editor > tbody > tr:first-child > td:nth-child(2),
 #msw-modern-root .msw-modern-actions > div[t="1"][idnumber] > table.msw-branch-editor > tbody > tr:first-child > td:nth-child(3) {flex-basis:100%}
 #msw-modern-root .msw-branch-editor .msw-branch-kv {flex:0 0 calc((100% - 6px)/2);max-width:calc((100% - 6px)/2);flex-direction:column;align-items:stretch;justify-content:flex-start;white-space:normal}
 #msw-modern-root .msw-branch-editor .msw-branch-kv > span {white-space:normal;overflow-wrap:normal;word-break:normal}
 #msw-modern-root .msw-branch-editor .msw-branch-kv select {width:100%;max-width:100%}
}
@container (max-width:320px) {
 #msw-modern-root .msw-branch-editor .msw-branch-kv {flex-basis:100%;max-width:100%}
}
@media (max-width:720px) {
 #msw-modern-root .msw-modern-actions > div[t="1"][idnumber] > table.msw-branch-editor > tbody > tr:first-child > td:nth-child(2),
 #msw-modern-root .msw-modern-actions > div[t="1"][idnumber] > table.msw-branch-editor > tbody > tr:first-child > td:nth-child(3) {flex-basis:100%}
}
@media (max-width:620px) {
 #msw-modern-root .msw-branch-editor .msw-branch-kv {flex:0 0 calc((100% - 6px)/2);max-width:calc((100% - 6px)/2);flex-direction:column;align-items:stretch;justify-content:flex-start;white-space:normal}
 #msw-modern-root .msw-branch-editor .msw-branch-kv > span {white-space:normal;overflow-wrap:normal;word-break:normal}
 #msw-modern-root .msw-branch-editor .msw-branch-kv select {width:100%;max-width:100%}
}
@media (max-width:320px) {
 #msw-modern-root .msw-branch-editor .msw-branch-kv {flex-basis:100%;max-width:100%}
}
/* Die FHEM-Tabellenstile (auch direkt auf TR/TD) duerfen nicht als fremde
   Farbstreifen durch die Karten scheinen. Strukturzellen transparent machen.
   Eigentliche Karten und Titel erhalten weiterhin dynamische Theme-Variablen. */
#msw-modern-root table.msw-branch-editor,
#msw-modern-root table.msw-branch-editor > tbody,
#msw-modern-root table.msw-branch-editor > tbody > tr,
#msw-modern-root table.msw-branch-editor > tbody > tr > td,
#msw-modern-root table.msw-branch-editor .msw-branch-cmd > tbody,
#msw-modern-root table.msw-branch-editor .msw-branch-cmd > tbody > tr,
#msw-modern-root table.msw-branch-editor .msw-branch-cmd > tbody > tr > td,
#msw-modern-root table.msw-branch-editor > tbody > tr > td > table:not(.msw-branch-cmd),
#msw-modern-root table.msw-branch-editor > tbody > tr > td > table:not(.msw-branch-cmd) > tbody,
#msw-modern-root table.msw-branch-editor > tbody > tr > td > table:not(.msw-branch-cmd) > tbody > tr,
#msw-modern-root table.msw-branch-editor > tbody > tr > td > table:not(.msw-branch-cmd) > tbody > tr > td,
#msw-modern-root table.msw-branch-editor tr.msw-branch-command > td:nth-child(2) > table,
#msw-modern-root table.msw-branch-editor tr.msw-branch-command > td:nth-child(2) > table > tbody,
#msw-modern-root table.msw-branch-editor tr.msw-branch-command > td:nth-child(2) > table > tbody > tr,
#msw-modern-root table.msw-branch-editor tr.msw-branch-command > td:nth-child(2) > table > tbody > tr > td {
 background:transparent!important;box-shadow:none!important;border:0!important;
}
#msw-modern-root table.msw-branch-editor .msw-branch-cmd {background:var(--msw-bg)!important;border-color:var(--msw-border)!important;box-shadow:none!important}
#msw-modern-root table.msw-branch-editor .msw-branch-cmd > tbody > tr > td.msw-branch-cmd-title {background:var(--msw-soft)!important}
#msw-modern-root table.msw-branch-editor > tbody > tr[name$="-PLAIN"] > td > table > tbody > tr > td {background:var(--msw-bg)!important}
#msw-modern-root table.msw-branch-editor .msw-branch-kv {background:var(--msw-bg)!important;border-color:var(--msw-border)!important}
#msw-modern-root table.msw-branch-editor .msw-branch-repeat-fields {background:var(--msw-bg)!important;border-color:var(--msw-border)!important}
#msw-modern-root table.msw-branch-editor .msw-branch-title-toggle {background:transparent!important;box-shadow:none!important}
#msw-modern-root table.msw-branch-editor :is(input[type="text"],input[type=""],input:not([type]),textarea) {
 background:var(--msw-card)!important;color:var(--msw-ink);border-color:var(--msw-border);
}
#msw-modern-root table.msw-branch-editor select {background-color:var(--msw-card)!important;color:var(--msw-ink);border-color:var(--msw-border)}
/* Auch die anderen Modern-Formulare von den alten Tabellenflaechen trennen.
   Gezielte Akzent-/Kartenflaechen unten wiederherstellen, Widget-Inhalte unangetastet. */
#msw-modern-root :is(table.msw-modern-trigger-form,table.msw-modern-event-form,table.msw-modern-triggerdetail-form,table.msw-modern-device-form),
#msw-modern-root :is(table.msw-modern-trigger-form,table.msw-modern-event-form,table.msw-modern-triggerdetail-form,table.msw-modern-device-form) > tbody,
#msw-modern-root :is(table.msw-modern-trigger-form,table.msw-modern-event-form,table.msw-modern-triggerdetail-form,table.msw-modern-device-form) > tbody > tr,
#msw-modern-root :is(table.msw-modern-trigger-form,table.msw-modern-event-form,table.msw-modern-triggerdetail-form,table.msw-modern-device-form) > tbody > tr > td,
#msw-modern-root #Distributor > table,
#msw-modern-root #Distributor > table > tbody,
#msw-modern-root #Distributor > table > tbody > tr,
#msw-modern-root #Distributor > table > tbody > tr > td,
#msw-modern-root .msw-modern-actions > table[id="MSwitchDetails"] > tbody > tr,
#msw-modern-root .msw-modern-actions > table[id="MSwitchDetails"] > tbody > tr > td {
 background:transparent!important;box-shadow:none!important;
}
#msw-modern-root .msw-modern-trigger-form .msw-trig-heading > td {background:var(--msw-soft)!important}
#msw-modern-root .msw-modern-event-form :is(.msw-evt-check,.msw-evt-manual,.msw-evt-log),
#msw-modern-root .msw-modern-triggerdetail-form .msw-td-field,
#msw-modern-root .msw-modern-device-form .msw-dev-status > td,
#msw-modern-root .msw-modern-device-form .msw-dev-list {background:var(--msw-bg)!important}
/* zwei Event-Optionen in einer Zeile.
   Die Original-TRs, Hilfe-Buttons, Checkboxen und Eventhandler bleiben erhalten.
   Flex-Wrap richtet sich nach der tatsaechlich verfuegbaren Inhaltsbreite. */
#msw-modern-root .msw-modern-event-form > tbody {
 display:flex;flex-wrap:wrap;column-gap:8px;
}
#msw-modern-root .msw-modern-event-form > tbody > tr {
 flex:0 0 100%;max-width:100%;
}
#msw-modern-root .msw-modern-event-form > tbody > tr.msw-evt-check {
 flex:1 1 360px;min-width:0;
 grid-template-columns:auto minmax(0,1fr) auto;
 align-items:center;
}
#msw-modern-root .msw-modern-event-form .msw-evt-check > .msw-evt-label label {
 overflow-wrap:normal;word-break:normal;
}
#msw-modern-root .msw-modern-event-form .msw-evt-check > .msw-evt-control {
 justify-content:flex-end;
}
@media (max-width:720px) {
 #msw-modern-root .msw-modern-event-form > tbody > tr.msw-evt-check {
  flex:0 0 100%;grid-template-columns:auto minmax(0,1fr) 44px;
 }
 #msw-modern-root .msw-modern-event-form .msw-evt-check > .msw-evt-control {
  justify-content:center;
 }
}
#msw-modern-root .msw-modern-native-overview {
 box-sizing:border-box;min-width:0;max-width:100%;margin:0 0 14px;padding:10px 12px;
 background:var(--msw-card);color:var(--msw-ink);border:1px solid var(--msw-border);
 border-radius:8px;overflow-x:auto;
}
#msw-modern-root .msw-modern-native-overview .msw-native-overview-block,
#msw-modern-root .msw-modern-native-overview .msw-native-overview-table,
#msw-modern-root .msw-modern-native-overview .msw-native-overview-table > tbody,
#msw-modern-root .msw-modern-native-overview .msw-native-overview-table > tbody > tr,
#msw-modern-root .msw-modern-native-overview .msw-native-overview-table > tbody > tr > :is(td,th) {
 background:transparent!important;color:inherit;box-shadow:none!important;border:0!important;
}
#msw-modern-root .msw-modern-native-overview .msw-native-overview-block {
 width:100%!important;max-width:100%;min-width:0;margin:0!important;padding:0!important;float:none;
}
#msw-modern-root .msw-modern-native-overview .msw-native-overview-heading {
 font:600 12px/1.4 system-ui,sans-serif;color:var(--msw-muted)!important;
 background:transparent!important;padding:0 0 6px!important;margin:0!important;border:0!important;
}
#msw-modern-root .msw-modern-native-overview .msw-native-overview-table {
 display:block;width:100%!important;max-width:100%;min-width:0;border-spacing:0;
 margin:0;padding:0;table-layout:auto;
}
#msw-modern-root .msw-modern-native-overview .msw-native-overview-table > tbody {
 display:block;min-width:0;width:100%;
}
#msw-modern-root .msw-modern-native-overview .msw-native-overview-row {
 display:flex;flex-wrap:wrap;justify-content:flex-start;align-items:center;
 gap:8px;min-width:0;max-width:100%;width:100%;
}
#msw-modern-root .msw-modern-native-overview .msw-native-overview-row > :is(td,th) {
 display:block;flex:0 1 auto;min-width:0;max-width:100%;width:auto!important;
 padding:2px 0!important;vertical-align:middle;white-space:normal;
}
#msw-modern-root .msw-modern-native-overview .msw-native-overview-row > :is(td,th) > :is(div,span):not(.slider):not(:has(.slider)) {
 min-width:0;max-width:100%;
}
/* Native Slider nicht in die MSwitch-Flexbreite zwingen: die FHEMWEB-
   Originalbreite und die dafuer berechnete Griffposition bleiben erhalten. */
#msw-modern-root .msw-modern-native-overview .msw-native-overview-row > :is(td,th):has(.slider) {
 flex:0 0 auto;
}
#msw-modern-root .msw-modern-native-overview .msw-native-overview-row > :is(td,th) > a,
#msw-modern-root .msw-modern-native-overview .msw-native-overview-row :is(.col1,.col2,.col3) > a {
 display:inline-flex;align-items:center;justify-content:center;gap:6px;min-height:32px;
 padding:5px 10px;border:1px solid var(--msw-border);border-radius:6px;
 color:var(--msw-accent);background:var(--msw-bg);text-decoration:none;box-sizing:border-box;
}
#msw-modern-root .msw-modern-native-overview .msw-native-overview-row a:hover {color:var(--msw-accent);text-decoration:underline}
#msw-modern-root .msw-modern-native-overview .msw-native-overview-row :is(a,input,button,select):focus-visible {
 outline:2px solid var(--msw-accent);outline-offset:2px;
}
#msw-modern-root .msw-modern-native-overview .msw-native-overview-row :is(input,select,button) {max-width:100%}
@media (max-width:720px) {
 #msw-modern-root .msw-modern-native-overview {padding:8px}
 #msw-modern-root .msw-modern-native-overview .msw-native-overview-row {gap:6px}
 #msw-modern-root .msw-modern-native-overview .msw-native-overview-row > :is(td,th) > a,
 #msw-modern-root .msw-modern-native-overview .msw-native-overview-row :is(.col1,.col2,.col3) > a {
  min-height:44px;
 }
 #msw-modern-root .msw-modern-native-overview .msw-native-overview-row :is(input[type="button"],button,select) {min-height:44px}
}
/* eigenstaendige Karte.
   Keine speziellen Eingriffe in die frei definierten Tabellen/Widgets des Benutzers. */
#msw-modern-root .msw-modern-systemextension {
 margin:0 0 14px;min-width:0;max-width:100%;overflow-x:auto;
 background:var(--msw-card);color:var(--msw-ink);border-color:var(--msw-border);
}
@media (max-width:720px) {
 #msw-modern-root .msw-modern-systemextension {padding:8px}
}
@media (max-width:720px) {
 #msw-modern-root .msw-modern-tabs {
  display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:7px;padding:7px;
 }
 #msw-modern-root .msw-modern-tabs button.msw-tab-lock-all {
  grid-column:1/-1;flex-direction:row;min-height:44px;width:100%;margin:0;
  gap:8px;justify-content:center;padding:7px 10px;font-size:13px;
 }
 #msw-modern-root .msw-modern-tabs button[data-msw-tab] {
  display:flex;align-items:center;justify-content:space-between;gap:5px;
  min-height:48px;min-width:0;width:100%;margin:0;padding:8px;
  font-size:clamp(12px,3.8vw,14px);line-height:1.25;text-align:left;
  white-space:normal;overflow-wrap:anywhere;border-color:var(--msw-border);
 }
 #msw-modern-root .msw-modern-tabs button[data-msw-tab="actions"]:last-child {grid-column:1/-1}
 #msw-modern-root .msw-modern-tabs .msw-tab-lock-hint {
  position:static;transform:none;flex:0 0 auto;gap:3px;white-space:nowrap;
 }
 /* Trigger-Zellen: die Breite der Zelle selbst statt nur des Eingabefelds setzen.
    FHEMWEB-Mobilstyles koennen die Tabellenzelle sonst stark verschmaelern. */
 #msw-modern-root .msw-modern-trigger-form > tbody > tr.msw-trig-field {
  width:100%;min-width:0;max-width:100%;
 }
 #msw-modern-root .msw-modern-trigger-form > tbody > tr.msw-trig-field > td.msw-trig-input {
  display:block!important;grid-column:1/-1;width:100%!important;min-width:0!important;
  max-width:100%!important;justify-self:stretch;box-sizing:border-box;
 }
 #msw-modern-root .msw-modern-trigger-form td.msw-trig-input :is(input[type="text"],select) {
  width:100%!important;max-width:100%!important;min-width:0!important;
 }
 #msw-modern-root .msw-modern-trigger-form[style*="collapse"],
 #msw-modern-root .msw-modern-trigger-form tr[style*="collapse"] {display:none!important}
}
@media (max-width:330px) {
 #msw-modern-root .msw-modern-tabs {grid-template-columns:minmax(0,1fr)}
}
@media (max-width:720px) {
 /* Die dritte und vierte Spalte fallen unter FHEMWEB-Mobilregeln.
    Diese Zellen sind Teil des modernen Grids und muessen bedienbar bleiben. */
 #msw-modern-root .msw-modern-event-form > tbody > tr.msw-evt-check {
  grid-template-columns:auto minmax(0,1fr) 44px;
 }
 #msw-modern-root .msw-modern-event-form > tbody > tr.msw-evt-check > td.msw-evt-control,
 #msw-modern-root .msw-modern-event-form > tbody > tr.msw-evt-manual > td.msw-evt-control {
  display:flex!important;visibility:visible!important;width:100%!important;
  min-width:0!important;max-width:100%!important;justify-self:stretch;
  box-sizing:border-box;
 }
 #msw-modern-root .msw-modern-event-form > tbody > tr.msw-evt-check > td.msw-evt-control {
  padding:0;align-items:center;justify-content:center;grid-column:3;
 }
 #msw-modern-root .msw-modern-event-form td.msw-evt-control :is(#eventsave,#eventmonitor) {
  display:inline-block!important;visibility:visible!important;
  width:24px!important;height:24px!important;flex:0 0 24px;margin:0;
 }
 #msw-modern-root .msw-modern-event-form > tbody > tr.msw-evt-manual > td.msw-evt-control {
  grid-column:1/-1;flex-direction:column;align-items:stretch;
 }
 #msw-modern-root .msw-modern-event-form td.msw-evt-control :is(#add_event,#aw_addevent) {
  width:100%!important;max-width:100%!important;min-width:0!important;
 }
 #msw-modern-root .msw-modern-triggerdetail-form > tbody > tr.msw-td-field > td.msw-td-source {
  display:block!important;visibility:visible!important;width:100%!important;
  min-width:0!important;max-width:100%!important;justify-self:stretch;
 }
 #msw-modern-root .msw-modern-triggerdetail-form > tbody > tr.msw-td-field > td.msw-td-control {
  display:flex!important;visibility:visible!important;grid-area:control;
  width:100%!important;min-width:0!important;max-width:100%!important;
  justify-self:stretch;box-sizing:border-box;flex-direction:column;
 }
 #msw-modern-root .msw-modern-triggerdetail-form td.msw-td-control :is(select,input[readonly]) {
  display:block!important;width:100%!important;min-width:0!important;
  max-width:100%!important;box-sizing:border-box;
 }
 /* Elternzeilen, die zur Laufzeit ausgeblendet sind, niemals einblenden. */
 #msw-modern-root .msw-modern-event-form tr[style*="collapse"],
 #msw-modern-root .msw-modern-triggerdetail-form tr[style*="collapse"] {display:none!important}
}
@media (max-width:720px) {
 #msw-modern-root .msw-modern-actions > table[id="MSwitchDetails"][name="noshowtask"] {
  width:100%!important;max-width:100%;margin:0 0 10px;border-spacing:0;
 }
 #msw-modern-root .msw-modern-actions > table[id="MSwitchDetails"][name="noshowtask"] > tbody,
 #msw-modern-root .msw-modern-actions > table[id="MSwitchDetails"][name="noshowtask"] > tbody > tr {
  width:100%;min-width:0;
 }
 #msw-modern-root .msw-modern-actions > table[id="MSwitchDetails"][name="noshowtask"] > tbody > tr > td {
  display:flex!important;flex-wrap:wrap;align-items:center;justify-content:space-between;
  width:100%!important;min-width:0;max-width:100%;padding:8px!important;
  font-size:0;line-height:0;white-space:normal!important;
 }
 #msw-modern-root .msw-modern-actions > table[id="MSwitchDetails"][name="noshowtask"] > tbody > tr > td > br,
 #msw-modern-root .msw-modern-actions > table[id="MSwitchDetails"][name="noshowtask"] + br {display:none}
 #msw-modern-root .msw-modern-actions > table[id="MSwitchDetails"][name="noshowtask"] > tbody > tr > td > input {
  flex:0 0 calc((100% - 6px)/2);width:calc((100% - 6px)/2)!important;min-width:0;
  max-width:100%;min-height:44px;margin:0 0 6px;padding:6px 5px;
  font:inherit;font-size:13px;line-height:1.3;white-space:normal;overflow-wrap:anywhere;
 }
 #msw-modern-root .msw-modern-actions > table[id="MSwitchDetails"][name="noshowtask"] #aw_show {
  flex-basis:100%;width:100%!important;
 }
 #msw-modern-root .msw-modern-actions > table[id="MSwitchDetails"][name="noshowtask"] > tbody > tr > td > span:not(#mswitch-id-filter) {
  flex:0 0 100%;width:100%;font-size:12px;line-height:1.4;
  color:var(--msw-muted);font-weight:600;margin:3px 0 5px;
 }
 #msw-modern-root .msw-modern-actions > table[id="MSwitchDetails"][name="noshowtask"] #mswitch-id-filter {
  display:flex;flex:0 0 100%;width:100%;min-width:0;gap:6px;
  align-items:center;justify-content:flex-start;font-size:13px;line-height:1.3;
 }
 #msw-modern-root .msw-modern-actions > table[id="MSwitchDetails"][name="noshowtask"] #mswitch-id-filter input[type="button"] {
  min-height:44px;min-width:44px;max-width:100%;padding:6px 10px;margin:0;
  border-radius:6px!important;font-size:13px;line-height:1.3;white-space:normal;
 }
}
@media (max-width:720px) {
 #msw-modern-root .msw-modern-actions > table[id="MSwitchDetails"]:has(> tbody > tr > td > input[onclick*="formsubmit("]) {
  width:100%!important;max-width:100%;margin:0;border-spacing:0;
 }
 #msw-modern-root .msw-modern-actions > table[id="MSwitchDetails"]:has(> tbody > tr > td > input[onclick*="formsubmit("]) > tbody > tr > td {
  display:block!important;width:100%!important;min-width:0;max-width:100%;
  padding:8px!important;white-space:normal!important;text-align:left;
 }
 #msw-modern-root .msw-modern-actions > table[id="MSwitchDetails"] > tbody > tr > td > input[onclick*="formsubmit("] {
  display:block;width:100%!important;max-width:100%;min-height:44px;
  margin:0 0 8px;white-space:normal;
 }
 #msw-modern-root .msw-modern-actions > table[id="MSwitchDetails"] #sort {
  display:block!important;width:100%!important;min-width:0!important;
  max-width:100%!important;min-height:44px;font-size:16px;margin:4px 0 0;
 }
 #msw-modern-root .msw-modern-diagnostic {
  grid-template-columns:minmax(0,40%) minmax(0,1fr);gap:8px 10px;
 }
 #msw-modern-root .msw-modern-diagnostic > dt,
 #msw-modern-root .msw-modern-diagnostic > dd {min-width:0;overflow-wrap:anywhere}
 /* last_exec_cmd ist der letzte Statuswert und kann sehr lang werden. */
 #msw-modern-root .msw-modern-diagnostic > dt:last-of-type,
 #msw-modern-root .msw-modern-diagnostic > dd:last-of-type {grid-column:1/-1}
 #msw-modern-root .msw-modern-diagnostic > dt:last-of-type {
  border-top:1px solid var(--msw-border);padding-top:8px;margin-top:3px;
 }
 #msw-modern-root .msw-modern-diagnostic > dd:last-of-type {
  padding:8px;border-radius:6px;background:var(--msw-bg);
  font:13px/1.5 ui-monospace,SFMono-Regular,Consolas,monospace;
  white-space:pre-wrap;overflow-wrap:anywhere;
 }
}
#msw-modern-root .msw-modern-tabs button.msw-disclosure-all {
 flex:0 0 auto;min-width:48px;display:inline-flex;flex-direction:column;
 align-items:center;justify-content:center;gap:4px;padding:4px 8px;
 margin-inline-end:3px;border-color:var(--msw-border);background:var(--msw-bg);
 color:var(--msw-accent);font-size:11px;line-height:1.2;font-weight:600;user-select:none;
}
#msw-modern-root .msw-modern-tabs button.msw-disclosure-all:hover {background:var(--msw-soft)}
#msw-modern-root .msw-modern-tabs button.msw-disclosure-all:disabled {opacity:.55;cursor:default}
#msw-modern-root .msw-modern-tabs button.msw-disclosure-all:focus-visible {outline:2px solid var(--msw-accent);outline-offset:1px}
#msw-modern-root .msw-disclosure-icon {position:relative;display:inline-block;width:14px;height:13px;flex:0 0 14px}
#msw-modern-root .msw-disclosure-icon::before,
#msw-modern-root .msw-disclosure-icon::after {
 content:"";position:absolute;left:4px;width:6px;height:6px;
 border-right:1.5px solid currentColor;border-bottom:1.5px solid currentColor;
 transform:rotate(45deg);top:0;
}
#msw-modern-root .msw-disclosure-icon::after {top:5px}
#msw-modern-root .msw-disclosure-all[data-msw-expanded="true"] .msw-disclosure-icon::before,
#msw-modern-root .msw-disclosure-all[data-msw-expanded="true"] .msw-disclosure-icon::after {transform:rotate(225deg)}
@media (max-width:720px) {
 #msw-modern-root .msw-modern-tabs button.msw-tab-lock-all,
 #msw-modern-root .msw-modern-tabs button.msw-disclosure-all {
  grid-column:auto;display:inline-flex;flex-direction:row;align-items:center;
  justify-content:center;gap:6px;min-height:44px;width:100%;margin:0;
  padding:7px 6px;font-size:13px;white-space:normal;overflow-wrap:anywhere;
 }
}
#msw-modern-root .msw-modern-empty-note {
 margin:6px 0 2px;padding:10px 12px;border:1px solid var(--msw-border);
 border-inline-start:3px solid var(--msw-accent);border-radius:6px;
 background:var(--msw-bg);color:var(--msw-muted);font-size:13px;
 line-height:1.55;overflow-wrap:anywhere;min-width:0;max-width:100%;
}
/* f18: #content.slim table.block tr td:nth-child(n+3) blendet im
   Portrait-Modus die nativen webCmd-Spalten aus. Nur die verschobene
   DeviceOverview davon ausnehmen, ohne andere Tabellen zu beeinflussen. */
@media (max-width:720px) {
 #content #msw-modern-root .msw-modern-native-overview table.msw-native-overview-table > tbody > tr.msw-native-overview-row > td:nth-child(n+3):not([hidden]),
 #content #msw-modern-root .msw-modern-native-overview table.msw-native-overview-table > tbody > tr.msw-native-overview-row > td:has(> .col3):not([hidden]) {
  display:block!important;visibility:visible!important;width:auto!important;min-width:0;max-width:100%;
 }
 #content #msw-modern-root .msw-modern-native-overview tr.msw-native-overview-row > td > .col3:not([hidden]) {
  display:block!important;visibility:visible!important;width:auto!important;max-width:100%;
 }
}
/* Mobile Event-Zuordnung: jede bestehende oder neu angelegte Zeile als Karte.
   Originale IDs, Werte, Handler und ID-Farbe bleiben erhalten. */
@media (max-width:720px) {
 #msw-modern-root #Distributor,
 #msw-modern-root #Distributor > table,
 #msw-modern-root #Distributor > table > tbody {
  display:block;width:100%!important;min-width:0;max-width:100%;margin:0;padding:0;border:0;border-spacing:0;
 }
 #msw-modern-root #Distributor > table > tbody > tr {
  display:block;width:100%;min-width:0;max-width:100%;margin:0 0 10px;padding:0;
 }
 #msw-modern-root #Distributor > table > tbody > tr > td {
  display:block!important;width:100%!important;min-width:0;max-width:100%;padding:0!important;
  white-space:normal!important;border:0;
 }
 #msw-modern-root #Distributor > table > tbody > tr:not(:has(input,select,button)) {display:none!important}
 #msw-modern-root #Distributor .msw-dist-gap {display:none}
 #msw-modern-root #Distributor > table > tbody > tr:has(#aw_dist1) > td {
  display:grid!important;grid-template-columns:minmax(0,1fr);gap:8px;align-items:center;
 }
 #msw-modern-root #Distributor > table > tbody > tr:has(#aw_dist1):has(input.msw-context-help) > td {
  grid-template-columns:auto minmax(0,1fr);
 }
 #msw-modern-root #Distributor .msw-dist-header-label {font-weight:600;min-width:0;overflow-wrap:anywhere}
 #msw-modern-root #Distributor #aw_dist1 {grid-column:1/-1;width:100%;min-height:44px}
 #msw-modern-root #Distributor > table > tbody > tr:has(> td[id^="line1-"] select) {
  border:1px solid var(--msw-border);border-radius:8px;padding:10px;background:var(--msw-bg)!important;
 }
 #msw-modern-root #Distributor > table > tbody > tr > td[id^="line1-"] {
  display:flex!important;flex-direction:column;align-items:stretch;gap:6px;margin-bottom:10px;
 }
 #msw-modern-root #Distributor > table > tbody > tr > td[id^="line2-"] {
  display:grid!important;grid-template-columns:repeat(2,minmax(0,1fr));gap:6px 8px;align-items:stretch;
 }
 #msw-modern-root #Distributor :is(.msw-dist-event-label,.msw-dist-id-label,.msw-dist-cmd-label) {
  font-size:12px;line-height:1.35;font-weight:600;color:var(--msw-muted);
 }
 #msw-modern-root #Distributor .msw-dist-id-label {grid-area:1/1}
 #msw-modern-root #Distributor .msw-dist-cmd-label {grid-area:1/2}
 #msw-modern-root #Distributor select[id^="ideventID"] {grid-area:2/1}
 #msw-modern-root #Distributor select[id^="ideventCMD"] {grid-area:2/2}
 #msw-modern-root #Distributor button.msw-modern-route {grid-area:3/1}
 #msw-modern-root #Distributor input[onclick^="deletedistributor("] {grid-area:3/2}
 #msw-modern-root #Distributor :is(select,input[type="button"],button.msw-modern-route) {
  min-height:44px;min-width:0;max-width:100%;font-size:14px;white-space:normal;
 }
 #msw-modern-root #Distributor :is(select,button.msw-modern-route,input[onclick^="deletedistributor("]) {width:100%!important;margin:0!important}
 #msw-modern-root #Distributor select[id^="ideventNR"] {font-size:16px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
 #msw-modern-root #Distributor > table > tbody > tr:has(#aw_dist) {border-top:1px solid var(--msw-border);padding-top:10px;margin-bottom:0}
 #msw-modern-root #Distributor #aw_dist {width:100%;min-height:44px}
}
/* DeviceOverview im Handy-Hochformat mittig ausrichten.
   Auch bei Umbruch jede Zeile zentrieren, Slider-Geometrie unveraendert. */
@media (max-width:720px) and (orientation:portrait) {
 #msw-modern-root .msw-modern-native-overview .msw-native-overview-row {
  justify-content:center;
 }
 #msw-modern-root .msw-modern-native-overview .msw-native-overview-row > :is(td,th):not(:has(.slider)),
 #msw-modern-root .msw-modern-native-overview .msw-native-overview-row > :is(td,th) > :is(.col1,.col2,.col3,.dval):not(:has(.slider)) {
  text-align:center!important;
 }
}
#msw-modern-root input[type="button"].msw-context-help {
 box-sizing:border-box!important;flex:0 0 auto;min-width:32px!important;width:32px!important;
 max-width:32px!important;height:32px!important;min-height:32px!important;
 margin:0!important;padding:0!important;border:0!important;border-radius:8px!important;
 color:var(--msw-accent)!important;background:transparent!important;background-image:none!important;
 box-shadow:none!important;font:400 25px/1 Arial,system-ui,sans-serif!important;
 text-align:center;vertical-align:middle;cursor:pointer;
}
#msw-modern-root input[type="button"].msw-context-help:hover {background:var(--msw-soft)!important}
#msw-modern-root input[type="button"].msw-context-help:focus-visible {outline:2px solid var(--msw-accent);outline-offset:-2px}
#msw-modern-root .msw-modern-trigger-form .msw-trig-helpcol {width:36px}
#msw-modern-root .msw-modern-trigger-form:not(:has(.msw-context-help)) .msw-trig-helpcol {width:0}
#msw-modern-root .msw-modern-trigger-form .msw-trig-help {padding:0!important;text-align:right}
#msw-modern-root .msw-modern-event-form > tbody > tr.msw-evt-check {grid-template-columns:minmax(0,1fr) auto auto}
#msw-modern-root .msw-modern-event-form > tbody > tr.msw-evt-manual {grid-template-columns:minmax(0,37%) minmax(0,1fr) auto}
#msw-modern-root .msw-modern-event-form :is(.msw-evt-check,.msw-evt-manual) > td.msw-evt-label {grid-area:1/1}
#msw-modern-root .msw-modern-event-form :is(.msw-evt-check,.msw-evt-manual) > td.msw-evt-control {grid-area:1/2}
#msw-modern-root .msw-modern-event-form :is(.msw-evt-check,.msw-evt-manual) > td.msw-evt-help {grid-area:1/3;justify-self:end;padding:0!important}
#msw-modern-root .msw-modern-triggerdetail-form .msw-td-field {grid-template-columns:minmax(0,37%) minmax(0,1fr) auto;grid-template-areas:"action control help" "source control help"}
#msw-modern-root .msw-modern-triggerdetail-form .msw-td-help {justify-self:end;padding:0!important}
#msw-modern-root :is(.msw-evt-help,.msw-td-help,.msw-trig-help):not(:has(input.msw-context-help)) {padding:0!important}
#msw-modern-root .msw-branch-editor .msw-branch-cmd > tbody > tr:has(>td:first-child > input.msw-context-help) {grid-template-columns:minmax(0,1fr) auto}
#msw-modern-root .msw-branch-editor .msw-branch-cmd > tbody > tr:has(>td:first-child > input.msw-context-help) > td:first-child {grid-column:2;grid-row:1;align-self:start;justify-self:end}
#msw-modern-root .msw-branch-editor .msw-branch-cmd > tbody > tr:has(>td:first-child > input.msw-context-help) > td:nth-child(2) {grid-column:1;grid-row:1}
#msw-modern-root .msw-branch-editor .msw-branch-cmd > tbody > tr:has(>td:first-child > input.msw-context-help) > td:nth-child(n+3) {grid-column:1}
#msw-modern-root .msw-branch-repeat-fields > .msw-context-help,
#msw-modern-root .msw-dev-status .msw-context-help {order:99;margin-left:auto!important}
@media (max-width:720px) {
 #msw-modern-root input[type="button"].msw-context-help {width:44px!important;min-width:44px!important;max-width:44px!important;height:44px!important;min-height:44px!important}
 #msw-modern-root .msw-modern-trigger-form > tbody > tr.msw-trig-field {grid-template-columns:minmax(0,1fr) auto}
 #msw-modern-root .msw-modern-trigger-form > tbody > tr.msw-trig-field > td:first-child {grid-area:1/1}
 #msw-modern-root .msw-modern-trigger-form > tbody > tr.msw-trig-field > td.msw-trig-help:not(:has(input.msw-context-help)) {display:none!important}
 #msw-modern-root .msw-modern-trigger-form > tbody > tr.msw-trig-field > td.msw-trig-help:has(input.msw-context-help) {grid-area:1/2;display:block!important;visibility:visible!important;width:auto!important;justify-self:end}
 #msw-modern-root .msw-modern-trigger-form > tbody > tr.msw-trig-field > td.msw-trig-input {grid-row:2;grid-column:1/-1}
 #msw-modern-root .msw-modern-event-form > tbody > tr.msw-evt-check {grid-template-columns:minmax(0,1fr) 32px auto}
 #msw-modern-root .msw-modern-event-form > tbody > tr.msw-evt-check > td.msw-evt-control {grid-area:1/2}
 #msw-modern-root .msw-modern-event-form > tbody > tr.msw-evt-manual {grid-template-columns:minmax(0,1fr) auto}
 #msw-modern-root .msw-modern-event-form > tbody > tr.msw-evt-manual > td.msw-evt-help {grid-area:1/2}
 #msw-modern-root .msw-modern-event-form > tbody > tr.msw-evt-manual > td.msw-evt-control {grid-row:2;grid-column:1/-1}
 #msw-modern-root :is(.msw-evt-help,.msw-td-help):has(input.msw-context-help) {display:block!important;visibility:visible!important;width:auto!important;min-width:0!important;max-width:100%}
 #msw-modern-root .msw-modern-triggerdetail-form .msw-td-field {grid-template-columns:minmax(0,1fr) auto;grid-template-areas:"action help" "source help" "control control"}
 #msw-modern-root #Distributor > table > tbody > tr:has(#aw_dist1):has(input.msw-context-help) > td {grid-template-columns:minmax(0,1fr) auto}
 #msw-modern-root #Distributor .msw-dist-header-label {grid-area:1/1}
 #msw-modern-root #Distributor #aw_dist1 {grid-row:2}
 #msw-modern-root #Distributor > table > tbody > tr:has(#aw_dist1) input.msw-context-help {grid-area:1/2;justify-self:end}
}
/* Context help: leading position */ 
#msw-modern-root .msw-branch-editor .msw-branch-cmd > tbody > tr:has(>td:first-child > input.msw-context-help) {grid-template-columns:auto minmax(0,1fr)}
#msw-modern-root .msw-branch-editor .msw-branch-cmd > tbody > tr:has(>td:first-child > input.msw-context-help) > td:first-child {grid-column:1;justify-self:start}
#msw-modern-root .msw-branch-editor .msw-branch-cmd > tbody > tr:has(>td:first-child > input.msw-context-help) > td:nth-child(2),#msw-modern-root .msw-branch-editor .msw-branch-cmd > tbody > tr:has(>td:first-child > input.msw-context-help) > td:nth-child(n+3) {grid-column:2}
#msw-modern-root .msw-branch-editor input.msw-context-help {order:-1;margin-left:0!important}
#msw-modern-root .msw-dev-status .msw-context-help {order:-1;margin-left:0!important}
#msw-modern-root .msw-modern-device-form .msw-dev-status > td {background:transparent!important;box-shadow:none!important;border:0!important;padding:0!important;min-height:0!important;justify-content:flex-start}
#msw-modern-root .msw-modern-device-form .msw-dev-status:not(:has(input:not(.msw-context-help))) > td {width:max-content;max-width:100%}
@media (max-width:900px), (pointer:coarse) {
#msw-modern-root .msw-modern-device-form .msw-dev-status:has(input.msw-context-help):not(:has(input:not(.msw-context-help))) {display:none!important}
}
#msw-modern-root .msw-modern-triggerdetail-form .msw-td-field {grid-template-columns:auto minmax(0,37%) minmax(0,1fr);grid-template-areas:"help action control" "help source control"}
#msw-modern-root .msw-modern-triggerdetail-form .msw-td-help {justify-self:start}
@media(max-width:720px) {
#msw-modern-root .msw-modern-triggerdetail-form .msw-td-field {grid-template-columns:auto minmax(0,1fr);grid-template-areas:"help action" "help source" "control control"}
}
/* Desktop: contextual help on the left */
@media (min-width:901px) and (pointer:fine) {
#msw-modern-root .msw-modern-trigger-form colgroup {display:none}
#msw-modern-root .msw-modern-trigger-form,#msw-modern-root .msw-modern-trigger-form > tbody {display:block;width:100%}
#msw-modern-root .msw-modern-trigger-form > tbody > tr:not(.msw-trig-field) {display:block}
#msw-modern-root .msw-modern-trigger-form > tbody > tr:not(.msw-trig-field) > td {display:block}
#msw-modern-root .msw-modern-trigger-form > tbody > tr.msw-trig-field {display:grid;grid-template-columns:36px minmax(0,35%) minmax(0,1fr);align-items:center}
#msw-modern-root .msw-modern-trigger-form > tbody > tr.msw-trig-field > td:first-child {grid-area:1/2}
#msw-modern-root .msw-modern-trigger-form > tbody > tr.msw-trig-field > td.msw-trig-input {grid-area:1/3;min-width:0}
#msw-modern-root .msw-modern-trigger-form > tbody > tr.msw-trig-field > td.msw-trig-help {grid-area:1/1;text-align:left;justify-self:start}
#msw-modern-root .msw-modern-trigger-form .msw-trig-alert:has(td:empty),#msw-modern-root .msw-modern-trigger-form .msw-trig-optional:not(:has(input)) {display:none}
#msw-modern-root .msw-modern-event-form > tbody > tr.msw-evt-check {grid-template-columns:36px minmax(0,1fr) auto}
#msw-modern-root .msw-modern-event-form > tbody > tr.msw-evt-manual {grid-template-columns:36px minmax(0,35%) minmax(0,1fr)}
#msw-modern-root .msw-modern-event-form :is(.msw-evt-check,.msw-evt-manual) > td.msw-evt-label {grid-area:1/2}
#msw-modern-root .msw-modern-event-form :is(.msw-evt-check,.msw-evt-manual) > td.msw-evt-control {grid-area:1/3;min-width:0}
#msw-modern-root .msw-modern-event-form :is(.msw-evt-check,.msw-evt-manual) > td.msw-evt-help {grid-area:1/1;justify-self:start}
}
/* Mobile: no context help, normal branch flow */
@media (max-width:900px), (pointer:coarse) {
#msw-modern-root input.msw-context-help,#msw-modern-root input[type="button"][onclick^="hilfe("],#msw-modern-root :is(.msw-evt-help,.msw-td-help,.msw-trig-help) {display:none!important}
#msw-modern-root .msw-modern-actions > div[t="1"][idnumber] {container-type:normal;contain:none!important;height:auto!important;max-height:none!important;overflow-x:auto;position:relative;clear:both;}
#msw-modern-root .msw-branch-editor .msw-branch-cmd > tbody > tr:has(>td:first-child > input.msw-context-help) {grid-template-columns:0 minmax(0,1fr)!important;column-gap:0!important}
#msw-modern-root .msw-branch-editor .msw-branch-cmd > tbody > tr > td:first-child:has(input.msw-context-help) {display:none!important}
#msw-modern-root .msw-branch-editor .msw-branch-cmd > tbody > tr:has(>td:first-child > input.msw-context-help) > td:nth-child(n+2) {grid-column:2!important}
#msw-modern-root .msw-modern-triggerdetail-form .msw-td-field {grid-template-columns:minmax(0,1fr)!important;grid-template-areas:"action" "source" "control"!important}
#msw-modern-root .msw-modern-trigger-form > tbody > tr.msw-trig-field {grid-template-columns:minmax(0,1fr)!important}
#msw-modern-root .msw-modern-event-form > tbody > tr.msw-evt-check {grid-template-columns:minmax(0,1fr) auto!important}
#msw-modern-root .msw-modern-event-form > tbody > tr.msw-evt-manual {grid-template-columns:minmax(0,1fr)!important}
}
.msw-native-settings-toggle {display:none}
@media (max-width:720px) {
 #msw-modern-root > .msw-native-settings-toggle {
  display:flex!important;position:static!important;float:none!important;clear:both;
  width:100%!important;min-width:0;box-sizing:border-box;justify-content:center;
  align-items:center;margin:3px 0 -4px;padding:0;
 }
 #msw-modern-root > .msw-native-settings-toggle > button {
  display:flex!important;align-items:center;justify-content:center;position:static!important;
  float:none!important;transform:none!important;box-sizing:border-box;
  width:44px!important;height:38px!important;min-width:44px!important;min-height:38px!important;
  border:0!important;border-radius:0!important;box-shadow:none!important;
  color:var(--msw-muted,currentColor)!important;background:transparent!important;
  cursor:pointer;padding:0!important;margin:0!important;line-height:1!important;
 }
 #msw-modern-root > .msw-native-settings-toggle > button svg {flex:none;width:20px;height:20px;opacity:.55}
 #msw-modern-root > .msw-native-settings-toggle > button:is(:hover,:focus-visible,[aria-expanded="true"]) svg {
  color:var(--msw-accent,currentColor);opacity:1;
 }
 #msw-modern-root > .msw-native-settings-toggle > button:focus-visible {outline:2px solid var(--msw-accent,currentColor);outline-offset:2px}
 .msw-native-settings-panel {
  display:flow-root!important;position:relative!important;float:none!important;clear:both;
  width:100%!important;box-sizing:border-box;min-width:0;max-width:100%;
  margin:8px 0 12px!important;padding:10px 8px;border:1px solid var(--msw-border,currentColor);
  border-radius:10px;background:var(--msw-card,transparent);color:var(--msw-ink,inherit);
  overflow-x:auto;overflow-wrap:anywhere;
 }
 .msw-native-settings-spacer {display:none!important}
 #content .msw-native-command-card {
  display:flex!important;flex-direction:column!important;align-items:stretch!important;gap:0!important;
  position:relative!important;float:none!important;clear:both;
  width:100%!important;box-sizing:border-box;min-width:0;max-width:100%;
  margin:8px 0 0!important;padding:7px 10px!important;
  border:1px solid var(--msw-border,currentColor);border-radius:10px;
  background:var(--msw-card,transparent);color:var(--msw-ink,inherit);
  overflow-wrap:anywhere;font-family:system-ui,-apple-system,BlinkMacSystemFont,"Segoe UI",sans-serif;
  font-size:12px!important;line-height:1.35!important;
 }
 #content .msw-native-command-card > :is(div,form,table) {
  display:flow-root!important;position:relative!important;float:none!important;clear:both;
  width:100%!important;min-width:0;max-width:100%;box-sizing:border-box;margin:0!important;
 }
 #content .msw-native-command-card > table {display:table!important}
 #content .msw-native-command-card :is(div,form)[cmd] {
  display:flow-root!important;position:relative!important;float:none!important;clear:both;
  width:100%!important;box-sizing:border-box;min-width:0;max-width:100%;
  padding:7px 0!important;margin:0!important;border:0!important;border-radius:0!important;
  background:transparent!important;overflow-wrap:anywhere;font-size:12px!important;
  line-height:1.35!important;color:var(--msw-muted,inherit);
 }
 #content .msw-native-command-card :is(div,form)[cmd]+:is(div,form)[cmd] {
  border-top:1px solid var(--msw-border,currentColor)!important;
 }
 #content .msw-native-command-card :is(div,form)[cmd] :is(select,textarea,input[type="text"],input[type="number"]):not(.slider *) {
  box-sizing:border-box;min-width:0;max-width:100%;min-height:36px!important;
  font-size:14px!important;line-height:1.3!important;color:var(--msw-accent,inherit)!important;
  border:1px solid var(--msw-border,currentColor)!important;border-radius:6px!important;
  background-color:var(--msw-bg,transparent)!important;padding:5px 8px!important;margin:3px 0!important;
 }
 #content .msw-native-command-card :is(div,form)[cmd] :is(select,textarea,input[type="text"]):not(.slider *) {width:100%!important}
 #content .msw-native-command-card :is(div,form)[cmd] :is(input[type="submit"],input[type="button"])[value="set" i],
 #content .msw-native-command-card :is(div,form)[cmd] :is(input[type="submit"],input[type="button"])[value="get" i],
 #content .msw-native-command-card :is(div,form)[cmd] :is(input[type="submit"],input[type="button"])[value="attr" i],
 #content .msw-native-command-card :is(div,form)[cmd] > button {
  min-height:34px!important;min-width:48px!important;padding:4px 9px!important;
  margin:0 6px 3px 0!important;border:1px solid var(--msw-border,currentColor)!important;
  border-radius:6px!important;background:var(--msw-soft,transparent)!important;color:var(--msw-accent,inherit)!important;
  font-size:13px!important;font-weight:650!important;line-height:1.25!important;
 }
 #content .msw-native-command-card :is(div,form)[cmd] a {color:var(--msw-accent,inherit);font-weight:600}
 #content .msw-native-command-card :is(div,form)[cmd] .slider input {min-height:0}
 #content .msw-native-command-card > .msw-help-toolbar-modern {
  display:grid!important;grid-template-columns:repeat(3,minmax(0,1fr));gap:5px!important;
  border:0!important;border-top:1px solid var(--msw-border,currentColor)!important;
  border-radius:0!important;background:transparent!important;padding:7px 0 0!important;
 }
 #content .msw-native-command-card > .msw-help-toolbar-modern input[type="button"] {
  min-height:34px!important;font-size:11px!important;padding:4px 2px!important;
  color:var(--msw-accent,inherit)!important;border:0!important;background:transparent!important;
 }
 .msw-native-settings-panel .msw-native-footer {
  display:flow-root!important;float:none!important;clear:both;box-sizing:border-box;
  width:100%;margin:6px 0 0;padding:8px 0 0;border-top:1px solid var(--msw-border,currentColor);
  font-size:13px;line-height:1.5;
 }
 .msw-native-settings-panel .msw-native-footer > :is(a,label,select) {display:block;max-width:100%;margin:4px 0}
 .msw-native-settings-panel .msw-native-footer select {min-height:36px;max-width:100%}
 .msw-native-settings-panel.msw-native-settings-closed {display:none!important}
 .msw-native-settings-panel > :is(div,form,table) {max-width:100%;min-width:0;box-sizing:border-box}
 .msw-native-settings-panel :is(input:not([type="checkbox"]):not([type="radio"]),select,textarea) {max-width:100%;box-sizing:border-box}
}
</style>
MSW_MODERN_CSS
    my $native_overview = " data-msw-native-overview='1'";
    my $module_marker = $module_view ? " data-msw-module-view='1'" : '';
    $html .= "<div id='msw-modern-root' data-msw-device='$modern_device' data-language='" . lc($language) . "'$native_overview$module_marker>";
    # Bei einer aelteren Sprachdatei bleibt die Ansichtsbezeichnung lesbar.
    my $style_label = $texts->{style_modern};
    $style_label = 'modern' if !defined($style_label) || $style_label eq '' || $style_label eq '[style_modern]';
    my $uilabel = MSwitch_Modern_Escape($style_label);
    my $modulelabel = MSwitch_Modern_Escape($texts->{module});
    my $view_mobile = $texts->{view_mobile};
    my $view_desktop = $texts->{view_desktop};
    $view_mobile = $language eq 'DE' ? 'Handyansicht' : 'Mobile view'
        if !defined($view_mobile) || $view_mobile eq '' || $view_mobile eq '[view_mobile]';
    $view_desktop = $language eq 'DE' ? 'Desktopansicht' : 'Desktop view'
        if !defined($view_desktop) || $view_desktop eq '' || $view_desktop eq '[view_desktop]';
    $view_mobile = MSwitch_Modern_Escape($view_mobile);
    $view_desktop = MSwitch_Modern_Escape($view_desktop);
    # Config-Service status is derived from the existing .msconfig lookup, not an Internal.
    my $config_installed = defined($confdevice) && length($confdevice);
    my $config_action = $config_installed ? 'openconf()' : 'instconf()';
    my $config_class = $config_installed ? ' is-installed' : '';
    my $config_key = $config_installed ? 'js_openconf' : 'js_installconf';
    my $config_label = $texts->{$config_key};
    if (!defined($config_label) || $config_label eq '' || $config_label eq "[$config_key]") {
        $config_label = $config_installed ? 'Open device' : 'Install device';
    }
    $config_label = MSwitch_Modern_Escape($config_label);
    my $disable_notice = '';
    if (IsDisabled($name)) {
        my $label = $texts->{OFFLINE} // '';
        $label = $language eq 'DE' ? 'Device ist abgeschaltet, Konfiguration ist moeglich' : 'Device is disabled; configuration is available'
            if $label eq '' || $label eq '[OFFLINE]';
        $disable_notice = "<div class='msw-header-disabled' role='status'>" . MSwitch_Modern_Escape($label) . "</div>";
    }
    $html .= "<header class='msw-modern-header'><div><div class='msw-modern-title'>$title</div><div class='msw-modern-sub'>$uilabel &middot; <span class='msw-view-mobile'>$view_mobile</span><span class='msw-view-desktop'>$view_desktop</span> &middot; $modulelabel $versiontext &middot; $mode &middot; $modelabel</div>$disable_notice</div>";
    $html .= "<div class='msw-header-tools'><button type='button' class='msw-header-config$config_class' onclick='$config_action' title='$config_label'><span class='msw-header-config-icon' aria-hidden='true'>&#9881;</span><span class='msw-header-config-text'><strong>Config-Service</strong><small>$config_label</small></span></button>";
    if (MSwitch_UndoEnabled()) {
        my $undo_label = $language eq 'DE' ? 'Letzte Aenderung rueckgaengig machen?' : 'Undo last change?';
        my $undo_ready = MSwitch_UndoAvailable($hash);
        my $undo_status = $undo_ready ? '' : ' disabled';
        $undo_label = $language eq 'DE' ? 'Keine Aenderung zum Rueckgaengigmachen' : 'No change to undo' unless $undo_ready;
        $undo_label = MSwitch_Modern_Escape($undo_label);
        $html .= "<button type='button' class='msw-header-config msw-header-undo' title='$undo_label' aria-label='$undo_label'$undo_status onclick='if(confirm(this.title)) undo(this);'><span class='msw-header-config-icon' aria-hidden='true'>&#8630;</span><strong>Undo</strong></button>";
    }
    $html .= "</div>";
    if (AttrVal($name, 'MSwitch_Help', '0') eq '1') {
        my $notice = $texts->{mobile_help_notice} // '';
        $html .= "<div class='msw-mobile-help-notice'>" . MSwitch_Modern_Escape($notice) . "</div>" if $notice ne '';
    }
    $html .= "</header>";
    my $visibility = MSwitch_Generator_Visibility($hash);
    $html .= MSwitch_Generator_HTML($name, $language, $visibility == 2) if $visibility;
    # Die native DeviceOverview wird anschliessend direkt nach dem header in
    # den DOM gesetzt, also vor dieser Karte. Keine neue Ausgabe bei leerem Inhalt.
    if ($system_html ne '') {
        $html .= "<div class='msw-modern-card msw-modern-systemextension'>$system_html</div>";
    }
    unless ($module_view) {
    $html .= "<div class='msw-modern-stats'><div class='msw-modern-stat'><span>" . (MSwitch_Modern_Escape($texts->{branches})) . "</span><strong data-msw-count='actions'>-</strong></div><div class='msw-modern-stat'><span>" . (MSwitch_Modern_Escape($texts->{routes})) . "</span><strong data-msw-count='routes'>-</strong></div>";
    # MSW_MODERN_DYNAMIC_TILE_SLOT: Erweiterungspunkt fuer weitere dynamische Kopfzeilen-Kacheln.
    # Bis auf Weiteres keine dritte Kachel; spaeter Live-Aktualisierung statt statischem Reading-Snapshot.
    $html .= "</div><nav class='msw-modern-tabs' aria-label='MSwitch'>";
    my $all_label = $texts->{tab_all};
    $all_label = $texts->{filter_all} if !defined($all_label) || $all_label eq '' || $all_label eq '[tab_all]';
    $all_label = 'All' if !defined($all_label) || $all_label eq '' || $all_label eq '[filter_all]';
    $all_label = MSwitch_Modern_Escape($all_label);
    $html .= "<button type='button' class='msw-tab-lock-all' data-msw-lock-all aria-pressed='false' data-msw-locked='false'><span class='msw-tab-lock-icon' aria-hidden='true'></span><span>$all_label</span></button>";
    my $disclosure_label = $texts->{disclosure_expand_all};
    $disclosure_label = $language eq 'DE' ? 'Alle aufklappen' : 'Expand all'
        if !defined($disclosure_label) || $disclosure_label eq '' || $disclosure_label eq '[disclosure_expand_all]';
    $disclosure_label = MSwitch_Modern_Escape($disclosure_label);
    $html .= "<button type='button' class='msw-disclosure-all' data-msw-disclosure-all data-msw-expanded='false' disabled><span class='msw-disclosure-icon' aria-hidden='true'></span><span data-msw-disclosure-label>$disclosure_label</span></button>";
    for my $tab (@tabs) {
        $html .= "<button type='button' data-msw-tab='$tab->[0]' aria-pressed='false'>$tab->[1]<span class='msw-tab-lock-hint' aria-hidden='true'>2&times;<span class='msw-tab-lock-icon'></span></span></button>";
    }
    $html .= "</nav>";
    # Warnungen und Informationen vor dem Trigger bleiben immer sichtbar.
    $html .= $parts[0];
    my @section = (
        ['trigger', MSwitch_Modern_Escape($texts->{section_trigger})],
        ['trigger', MSwitch_Modern_Escape($texts->{section_events})],
        ['distributor', MSwitch_Modern_Escape($texts->{section_distributor})],
        ['trigger', MSwitch_Modern_Escape($texts->{section_triggerdetails})],
        ['actions', MSwitch_Modern_Escape($texts->{section_devices})]
    );
    for my $i (0..4) {
        my $fragment = $parts[$i+1];
        next if $fragment !~ /\S/;
        my ($tab, $heading) = @{$section[$i]};
        if ($i == 4) {
            $html .= "<section class='msw-modern-section msw-modern-card' data-msw-panel='$tab'><details class='msw-modern-device-details' data-msw-view-key='devices' open><summary>$heading</summary>$fragment</details></section>";
        } elsif ($tab eq 'trigger') {
            # Alle Ausloeser-Bloecke wie die Geraeteverwaltung einklappbar machen.
            # Die Originalfelder bleiben im DOM und werden nicht deaktiviert.
            $html .= "<section class='msw-modern-section msw-modern-card' data-msw-panel='$tab'><details class='msw-modern-trigger-details' data-msw-view-key='trigger-$i' open><summary>$heading</summary>$fragment</details></section>";
        } elsif ($tab eq 'distributor') {
            # Wie die uebrigen Bereiche einklappbar; Original-Verteiler bleibt im DOM.
            $html .= "<section class='msw-modern-section msw-modern-card' data-msw-panel='$tab'><details class='msw-modern-distributor-details' data-msw-view-key='distributor' open><summary>$heading</summary>$fragment</details></section>";
        } else {
            $html .= "<section class='msw-modern-section msw-modern-card' data-msw-panel='$tab'><h3 class='msw-modern-section-title'>$heading</h3>$fragment</section>";
        }
    }
    my $branchheading = MSwitch_Modern_Escape($texts->{branches});
    # Gesamten Befehlszweigblock wie die Geraeteverwaltung auf-/zuklappbar machen.
    # Das originale HTML bleibt vollstaendig und unveraendert im DOM.
    $html .= "<section class='msw-modern-section msw-modern-card' data-msw-panel='actions'><details class='msw-modern-branch-details' data-msw-view-key='branches' open><summary>$branchheading<span class='msw-modern-dirty' data-msw-edited></span></summary><div class='msw-modern-actions'>$detailhtml</div></details></section>";
    if ($show_diagnosis) {
        # Nur bei aktiviertem Statistik-Attribut. Abruf erst beim Diagnose-Klick,
        # nicht bei jedem Seitenaufbau und nicht in den anderen Ansichten.
        if (AttrVal($name, 'MSwitch_Statistic', '0') eq '1') {
            # Alte Sprachdateien ohne die neuen Schluessel bleiben nutzbar.
            my $heading = $texts->{statistics_heading};
            $heading = $language eq 'DE' ? 'Statistik' : 'Statistics'
                if !defined($heading) || $heading eq '[statistics_heading]';
            $heading = MSwitch_Modern_Escape($heading);
            $html .= "<section class='msw-modern-section msw-modern-card msw-modern-statistics-panel' data-msw-panel='diagnosis'><details class='msw-modern-statistics-details' data-msw-view-key='statistics'><summary>$heading</summary><div class='msw-modern-statistics-content' aria-live='polite' aria-busy='false'></div></details></section>";
        }
        my $diagnosis = MSwitch_Modern_Escape($texts->{diagnosis_heading});
        $html .= "<section class='msw-modern-section msw-modern-card' data-msw-panel='diagnosis'><h3 class='msw-modern-section-title'>$diagnosis</h3><dl class='msw-modern-diagnostic'>";
        my @diagnostic = (
            ['State', ReadingsVal($name,'state','-')],
            ['MODEL', $hash->{MODEL}],
            ['eventCount', $hash->{eventCount}],
            ['last_ID', ReadingsVal($name,'last_ID','-')],
            ['last_cmd', ReadingsVal($name,'last_cmd','-')],
            ['last_exec_cmd', ReadingsVal($name,'last_exec_cmd','-')]
        );
        for my $item (@diagnostic) {
            $html .= '<dt>' . MSwitch_Modern_Escape($item->[0]) . '</dt><dd>' . MSwitch_Modern_Escape(defined $item->[1] ? $item->[1] : '-') . '</dd>';
        }
        $html .= "</dl></section>";
    }
    }
    $html .= "</div>";
    $html .= "<script type='text/javascript'>(function () {\n";
    $html .= "var texts = " . MSwitch_UI_Text_JSON($texts) . ";\n";
    $html .= <<'MSW_MODERN_JS';
    var root = document.getElementById('msw-modern-root');
    if (!root) return;
    var debugDetails = root.querySelector('.msw-modern-debug-details');
    if (debugDetails) {
        debugDetails.addEventListener('toggle', function () {
            if (!debugDetails.open) return;
            var scroll = debugDetails.querySelector('#autoscroll');
            var log = debugDetails.querySelector('textarea[id="log"]');
            if (scroll && scroll.checked && log) log.scrollTop = log.scrollHeight;
        });
    }
    function applyFhemTheme() {
        if (!window.getComputedStyle || !root.parentElement || !root.style) return;
        function style(el) { return el ? window.getComputedStyle(el) : null; }
        function rgba(value) {
            var match = String(value || '').trim().match(/^rgba?\(\s*([\d.]+%?)[,\s]+([\d.]+%?)[,\s]+([\d.]+%?)(?:\s*[,/]\s*([\d.]+%?))?\s*\)$/i);
            if (!match) return null;
            function channel(v) { return Math.max(0,Math.min(255,parseFloat(v)*(v.endsWith('%')?2.55:1))); }
            var alpha = match[4] === undefined ? 1 : Math.max(0,Math.min(1,parseFloat(match[4])*(match[4].endsWith('%')?.01:1)));
            return [channel(match[1]),channel(match[2]),channel(match[3]),alpha];
        }
        function mix(from,to,amount) {
            return [0,1,2].map(function (i) { return from[i]*(1-amount)+to[i]*amount; });
        }
        function rgb(value) { return 'rgb('+value.map(function (v) { return Math.round(v); }).join(', ')+')'; }
        function luminance(value) {
            var c = value.map(function (v) { v=v/255; return v<=.04045?v/12.92:Math.pow((v+.055)/1.055,2.4); });
            return .2126*c[0]+.7152*c[1]+.0722*c[2];
        }
        function contrast(a,b) { var x=luminance(a), y=luminance(b); return (Math.max(x,y)+.05)/(Math.min(x,y)+.05); }
        function readable(value,bg,toward) {
            for (var step=0;step<=10;step++) {
                var candidate=mix(value,toward,step/10);
                if (contrast(candidate,bg)>=4.5) return candidate;
            }
            return contrast([0,0,0],bg)>=contrast([255,255,255],bg)?[0,0,0]:[255,255,255];
        }
        // Transparente und halbtransparente FHEM-Flaechen auf den
        // tatsaechlichen Hintergrund des Elternbaumes verrechnen.
        var parentStyle=style(root.parentElement);
        var parentInk=rgba(parentStyle && parentStyle.color);
        var fallback=parentInk && luminance(parentInk.slice(0,3))>.5?[20,20,20]:[255,255,255];
        function effectiveBackground(el) {
            var layers=[];
            for (var node=el;node;node=node.parentElement) {
                var cs=style(node), layer=rgba(cs && cs.backgroundColor);
                // Vollstaendig transparente Farben ueberspringen.
                if (layer && layer[3]>0) {
                    layers.push(layer);
                    if (layer[3]>=1) break;
                }
            }
            var out=fallback.slice();
            for (var i=layers.length-1;i>=0;i--) out=mix(out,layers[i],layers[i][3]);
            return out;
        }
        var page=effectiveBackground(root.parentElement);
        var preferredInk=parentInk ? parentInk.slice(0,3) : (luminance(page)>.45?[0,0,0]:[255,255,255]);
        var ink=readable(preferredInk,page,preferredInk);
        // FHEM-eigene Tabellen ausserhalb des neuen Blocks verwenden;
        // die eigenen CSS-Variablen duerfen NICHT zur Farbquelle werden.
        var content=root.closest('#content') || document.body || document.documentElement;
        function outside(el) { return !root.contains(el) && !el.contains(root); }
        function visibleCandidate(selector) {
            if (!content) return null;
            var elements=Array.from(content.querySelectorAll(selector)).filter(outside);
            return elements.find(function (el) { return el.getClientRects && el.getClientRects().length>0; }) || null;
        }
        var row=visibleCandidate('table.block tr.even > td, table.block tr.odd > td')
            || visibleCandidate('table.block tr.even, table.block tr.odd');
        var sample=row ? effectiveBackground(row) : page;
        var card=mix(page,sample,.65);
        // Auch bei monochromen Styles eine dezente Abgrenzung beibehalten.
        if (Math.abs(luminance(page)-luminance(card))<.025) card=mix(page,ink,.035);
        ink=readable(ink,card,ink);
        // Die native Akzentfarbe muss unabhaengig vom mobilen Klappzustand
        // bleiben. Keine Farben aus unseren bereits gestalteten Karten lesen.
        // Ein neutraler Textlink darf eine vorhandene native Akzentfarbe
        // nicht verdraengen (z.B. schwarzer Link, gruene FHEM-Selects).
        function nativeAccent() {
            function isNative(el) {
                return outside(el) && !el.closest('.msw-native-command-card,.msw-native-settings-toggle,.msw-help-toolbar-modern');
            }
            function chromatic(c) {
                return c && c[3]>.05 && Math.max(c[0],c[1],c[2])-Math.min(c[0],c[1],c[2])>=12;
            }
            function getColor(el) {
                var cs=style(el);
                return rgba(cs && cs.color);
            }
            var candidates=[], nativeSelectors=['table.block a[href]','a[href]','select'];
            nativeSelectors.forEach(function (selector) {
                Array.from(content.querySelectorAll(selector)).filter(isNative).forEach(function (el) {
                    var c=getColor(el);
                    if (c && c[3]>.05) candidates.push(c);
                });
            });
            // FHEMWEB kann die einzigen nativen Controls in das Modul
            // verschieben. Die unsichtbare, kurzlebige Probe erhaelt den
            // echten FHEM-Style ausserhalb aller MSwitch-CSS-Karten.
            var probe=document.createElement('span');
            probe.style.cssText='position:absolute!important;visibility:hidden!important;pointer-events:none!important;left:0;top:0;width:0;height:0;overflow:hidden;';
            probe.setAttribute('aria-hidden','true');
            try {
                var a=document.createElement('a');
                a.setAttribute('href','#msw-native-accent-probe');
                a.textContent='x';
                a.tabIndex=-1;
                var select=document.createElement('select');
                select.tabIndex=-1;
                var option=document.createElement('option');
                option.textContent='x';
                select.appendChild(option);
                probe.appendChild(a);probe.appendChild(select);
                content.appendChild(probe);
                [a,select].forEach(function(el) {
                    var c=getColor(el);
                    if (c && c[3]>.05) candidates.push(c);
                });
            } finally { if (probe.parentNode) probe.remove(); }
            return candidates.find(chromatic) || candidates[0] || null;
        }
        var linkColor=nativeAccent();
        var accent=readable(linkColor ? linkColor.slice(0,3) : ink,card,ink);
        var soft=mix(card,accent,.10);
        accent=readable(accent,soft,ink);
        var muted=readable(mix(ink,card,.30),card,ink);
        var palette={
            '--msw-bg':page, '--msw-card':card, '--msw-ink':ink,
            '--msw-muted':muted, '--msw-border':mix(card,ink,.23),
            '--msw-accent':accent, '--msw-soft':soft
        };
        Object.keys(palette).forEach(function (key) { root.style.setProperty(key,rgb(palette[key])); });
        // Auch bereits versetzte mobile FHEM-Bloecke synchronisieren.
        Array.from(content.querySelectorAll('.msw-help-toolbar-modern,.msw-native-command-card,.msw-native-settings-panel,.msw-native-settings-toggle')).forEach(function (block) {
            Object.keys(palette).forEach(function (key) {
                block.style.setProperty(key,rgb(palette[key]));
            });
        });
    }

    var themePending=false;
    function scheduleFhemTheme() {
        if (themePending) return;
        themePending=true;
        var next=window.requestAnimationFrame || function (fn) { return window.setTimeout(fn,0); };
        next.call(window,function () { themePending=false; applyFhemTheme(); });
    }
    // Normaler FHEM-Stylewechsel laedt die Seite neu. Auch dynamisch
    // geladene / gewechselte Stylesheets und Theme-Klassen werden erfasst.
    applyFhemTheme();
    if (window.addEventListener) window.addEventListener('load',scheduleFhemTheme);
    if (document.addEventListener) document.addEventListener('load',function (event) {
        if (event.target && event.target.tagName === 'LINK') scheduleFhemTheme();
    },true);
    if (typeof MutationObserver !== 'undefined' && document.head) {
        var themeObserver=new MutationObserver(scheduleFhemTheme);
        themeObserver.observe(document.head,{childList:true,subtree:true,attributes:true,attributeFilter:['href','disabled','media','class','style']});
        if (document.documentElement) themeObserver.observe(document.documentElement,{attributes:true,attributeFilter:['class','style','data-theme','data-bs-theme']});
        if (document.body) themeObserver.observe(document.body,{attributes:true,attributeFilter:['class','style','data-theme','data-bs-theme']});
    }
    (function integrateNativeDeviceOverview() {
        if (root.getAttribute('data-msw-native-overview') !== '1') return;
        var device = root.getAttribute('data-msw-device');
        var content = root.closest('#content');
        if (!device || !content) return;
        // Ausschliesslich die Detailseite des eigenen Devices, nie Raumlisten.
        try {
            if (new URL(window.location.href).searchParams.get('detail') !== device) return;
        } catch (ignore) { return; }
        var integrated = false, stopped = false;
        function beforeRoot(node) {
            return node && content.contains(node) && !root.contains(node) &&
                !node.contains(root) && !!(node.compareDocumentPosition(root) & 4);
        }
        function normalized(value) {
            return String(value || '').trim().replace(/\s+/g,'').toLowerCase();
        }
        function namedOverview(node) {
            return ['id','name','data-name','data-group','group'].some(function (name) {
                return normalized(node.getAttribute(name)) === 'deviceoverview';
            });
        }
        function heading(node) {
            return node && normalized(node.textContent) === 'deviceoverview' &&
                !node.querySelector('input,select,textarea,[informid]');
        }
        function isDevice(node) {
            var elements = [node].concat(Array.from(node.querySelectorAll('[informid],[id],[dev],[data-device],[data-name],a[href]')));
            return elements.some(function (el) {
                var inform = el.getAttribute('informid');
                if (inform === device || inform === device+'-state') return true;
                if (['id','dev','data-device','data-name'].some(function (attr) {
                    return el.getAttribute(attr) === device;
                })) return true;
                if (!el.matches('a[href]')) return false;
                try {
                    var url = new URL(el.getAttribute('href'),window.location.href);
                    return url.origin === window.location.origin &&
                        url.searchParams.get('detail') === device;
                } catch (ignore) { return false; }
            });
        }
        function outsideTableText(node, table) {
            if (node === table) return '';
            if (node.nodeType === 3) return node.nodeValue || '';
            if (node.nodeType !== 1 || node.matches('script,style')) return '';
            return Array.from(node.childNodes).map(function (child) {
                return outsideTableText(child,table);
            }).join(' ');
        }
        function safeBlock(node, table) {
            if (!beforeRoot(node) || !node.matches('div,section,table')) return false;
            // Keine anderen Tabellen/Formulare oder Bedienelemente mitnehmen.
            if (Array.from(node.querySelectorAll('table')).some(function (nested) {
                return nested !== table && !table.contains(nested);
            })) return false;
            if (Array.from(node.querySelectorAll('form,input,select,textarea,button,[informid]')).some(function (el) {
                return !table.contains(el);
            })) return false;
            var outside = normalized(outsideTableText(node,table));
            return outside === '' || outside === 'deviceoverview';
        }
        function locateOverview() {
            var matches = [];
            Array.from(content.querySelectorAll('table')).filter(beforeRoot).forEach(function (table) {
                var rows = Array.from(table.rows || []);
                var deviceRows = rows.filter(isDevice);
                if (deviceRows.length !== 1) return;
                var row = deviceRows[0];
                // Die DeviceOverview ist die einzelne Geraetezeile. Ein separater
                // Titel-/Leer-TR ist erlaubt, eine mehrzeilige Raumliste nicht.
                if (rows.some(function (other) {
                    return other !== row && normalized(other.textContent) !== '' && !heading(other);
                })) return;
                var found = null, recognized = false;
                for (var block=table; safeBlock(block,table); block=block.parentElement) {
                    if (namedOverview(block) ||
                        normalized(outsideTableText(block,table)) === 'deviceoverview' ||
                        rows.some(function (r) { return r !== row && heading(r); }) ||
                        (table.caption && heading(table.caption))) recognized = true;
                    // Groessten eindeutig zugehoerigen Container behalten:
                    // z.B. makeTable und ggf. dessen roomoverview-Wrapper.
                    if (recognized) found = {nodes:[block],table:table,row:row};
                }
                // Manche FHEMWEB-Versionen benutzen eine separate Ueberschrift
                // direkt vor der Tabelle/ihrem Wrapper.
                if (!found) {
                    for (var group=table; safeBlock(group,table); group=group.parentElement) {
                        var title = group.previousElementSibling;
                        if (beforeRoot(title) && heading(title) && title.matches('div,span,h1,h2,h3,h4,label,p')) {
                            found = {nodes:[title,group],table:table,row:row};
                        }
                    }
                }
                if (found) matches.push(found);
            });
            // Im Zweifel nichts verschieben; kein generischer Tabellen-Umbau.
            return matches.length === 1 ? matches[0] : null;
        }
        function tryMove() {
            if (integrated || stopped || !root.isConnected) return;
            var header = root.querySelector('.msw-modern-header');
            if (!header || header.parentElement !== root) return;
            var candidate = locateOverview();
            if (!candidate) return;
            var nodes = candidate.nodes, table = candidate.table, row = candidate.row;
            // Respektiere FHEMWEB deviceOverview=never bzw. verdeckte Zeilen.
            if (!table.getClientRects().length || !row.getClientRects().length) return;
            var dock = document.createElement('div');
            dock.className = 'msw-modern-native-overview';
            dock.setAttribute('role','group');
            dock.setAttribute('aria-label',texts.device_controls);
            var positions = [], marks = [], nativeSliderStyles = [], sliderStyleChanges = [];
            // FHEMWEB hat die Original-Widgets zu diesem Zeitpunkt bereits aufgebaut.
            // Vor dem Verschieben nur die relevanten, eventuell geerbten Angaben
            // erfassen. Keine Breite, Griffposition, Farbe oder native Events aendern.
            var sliderProperties = ['box-sizing','font-family','font-size','font-weight',
                'font-style','line-height','letter-spacing','text-align'];
            if (window.getComputedStyle) {
                Array.from(row.querySelectorAll('.slider,.slider .handle')).forEach(function (el) {
                    var computed = window.getComputedStyle(el);
                    nativeSliderStyles.push({el:el,values:sliderProperties.map(function (prop) {
                        return {prop:prop,value:computed.getPropertyValue(prop)};
                    })});
                });
            }
            function preserveNativeSliderStyles() {
                nativeSliderStyles.forEach(function (entry) {
                    var computed = window.getComputedStyle(entry.el);
                    entry.values.forEach(function (saved) {
                        if (!saved.value || computed.getPropertyValue(saved.prop) === saved.value) return;
                        var style = entry.el.style;
                        sliderStyleChanges.push({el:entry.el,prop:saved.prop,
                            value:style.getPropertyValue(saved.prop),priority:style.getPropertyPriority(saved.prop)});
                        // Nur Angaben wiederherstellen, die sich tatsaechlich durch
                        // den neuen MSwitch-Container geaendert haben.
                        style.setProperty(saved.prop,saved.value,style.getPropertyPriority(saved.prop));
                    });
                });
            }
            // Die Form-Zugehoerigkeit darf sich durch das Verschieben nicht aendern.
            var controls = [];
            nodes.forEach(function (node) {
                controls = controls.concat(Array.from(node.querySelectorAll('input,select,textarea,button,output')).map(function (el) {
                    return {el:el,form:el.form};
                }));
            });
            function mark(node, cls) {
                if (!node.classList.contains(cls)) {
                    node.classList.add(cls);
                    marks.push({node:node,cls:cls});
                }
            }
            function undo() {
                stopped = true;
                // Geerbte Slider-Angaben wieder freigeben, falls der Umbau rueckgaengig wird.
                sliderStyleChanges.forEach(function (item) {
                    if (item.value) item.el.style.setProperty(item.prop,item.value,item.priority);
                    else item.el.style.removeProperty(item.prop);
                });
                sliderStyleChanges = [];
                // Position jedes Originalknotens ueber einen Kommentar wiederherstellen.
                positions.forEach(function (pos) {
                    if (pos.anchor.parentNode) {
                        pos.anchor.parentNode.insertBefore(pos.node,pos.anchor);
                        pos.anchor.parentNode.removeChild(pos.anchor);
                    }
                });
                marks.forEach(function (item) { item.node.classList.remove(item.cls); });
                if (dock.parentNode && !dock.childNodes.length) dock.parentNode.removeChild(dock);
                integrated = false;
            }
            try {
                header.insertAdjacentElement('afterend',dock);
                nodes.forEach(function (node) {
                    var anchor = document.createComment('MSW_EXPERIMENT_FHEMWEB_DEVICEOVERVIEW');
                    node.parentNode.insertBefore(anchor,node);
                    positions.push({node:node,anchor:anchor});
                    // Keine Kopie, kein innerHTML: IDs, Events, jQuery-Widgets und
                    // FHEMWEB-informid/setValueFn bleiben am Originalelement erhalten.
                    dock.appendChild(node);
                    mark(node,'msw-native-overview-block');
                });
                mark(table,'msw-native-overview-table');
                mark(row,'msw-native-overview-row');
                preserveNativeSliderStyles();
                // Den Originaltitel beibehalten, damit eventuelle FHEMWEB-Toggle-
                // Handler funktionsfaehig bleiben. Nur optisch modernisieren.
                Array.from(dock.querySelectorAll('div,span,h1,h2,h3,h4,label,p,caption,th,td')).filter(function (el) {
                    return !row.contains(el) && heading(el);
                }).forEach(function (el) { mark(el,'msw-native-overview-heading'); });
                if (controls.some(function (entry) { return entry.el.form !== entry.form; })) {
                    undo(); return;
                }
                integrated = true;
                // Sicherheitsleine auch ohne Dateiaenderung (optional Browser-Konsole).
                window.MSwitch_Modern_Restore_DeviceOverview = undo;
            } catch (ignore) {
                undo();
            }
        }
        // Erst nach den nativen FHEMWEB-Load-Handlern / Widget-Initialisierungen.
        // Kurze Wiederholungen nur fuer verzoegert aufgebaute Uebersichten.
        function afterLoad() {
            [0,200,800,1800].forEach(function (delay) {
                window.setTimeout(tryMove,delay);
            });
        }
        if (document.readyState === 'complete') afterLoad();
        else window.addEventListener('load',afterLoad,{once:true});
    })();
    // Nur Original-Elemente der eigenen FHEMWEB-Detailseite, keine Kopien.
    (function integrateMobileSettings() {
        var device = root.getAttribute('data-msw-device');
        var content = root.closest('#content');
        if (!device || !content || !window.matchMedia) return;
        try {
            if (new URL(window.location.href).searchParams.get('detail') !== device) return;
        } catch (ignore) { return; }
        var media = window.matchMedia('(max-width:720px)');
        var dock = null, toolbar = null, commandCard = null, footer = null, positions = [], controls = [];
        var open = false, stopped = false;
        var german = root.getAttribute('data-language') === 'de';
        function identify(node) {
            var elements = [node].concat(Array.from(node.querySelectorAll('select[id],select[name],form[id],div.makeTable,table,caption,th,td,h2,h3,h4,div,span,strong,label')));
            var commands = false, details = false;
            elements.forEach(function (el) {
                var id = el.id || '', name = el.getAttribute('name') || '';
                ['set','get','attr'].forEach(function (cmd) {
                    if (id === 'sel_'+cmd+device || name === 'sel_'+cmd+device ||
                        id === 'sel_'+cmd || name === 'sel_'+cmd) commands = true;
                });
                if (el.matches('div,span,strong,label,caption,th,td,h2,h3,h4,table')) {
                    var title = String(el.textContent || '').trim().toLowerCase();
                    if (/^(internals|readings|attributes|attribute|interne werte)$/.test(title)) details = true;
                    if (/^(internals|readings|attributes)$/.test(id.toLowerCase())) details = true;
                }
            });
            return {commands:commands,details:details};
        }
        function locate() {
            var marker = document.getElementById('msw-native-settings-end');
            if (!marker || !content.contains(marker)) return null;
            // Die Endmarke steht hinter dem vollstaendigen Modul inkl. Hilfeleiste.
            // Bei einem FHEMWEB-Wrapper auch eine Ebene weiter aussen suchen.
            for (var edge=marker; edge && edge!==content; edge=edge.parentElement) {
                var parent=edge.parentElement;
                if (!parent || !parent.matches('div,section,main,article,form,td')) continue;
                var nodes = Array.from(parent.children).slice(Array.from(parent.children).indexOf(edge)+1)
                    .filter(function (el) {
                        return !el.matches('script,style,link,template,meta,dialog,#rawDef,.ui-dialog,.ui-widget-overlay') &&
                            !el.contains(root) && !root.contains(el);
                    });
                var flags = nodes.map(identify);
                // Bei unbekannter Detailstruktur offen lassen statt fremde Felder ausblenden.
                if (flags.some(function (f) {return f.commands;}) && flags.some(function (f) {return f.details;})) {
                    return {parent:parent,nodes:nodes};
                }
            }
            return null;
        }
        // Native div[cmd] enthalten auch die dynamisch erzeugten Widgets und Hilfe.
        // Ganze Command-Container verschieben, nie einzelne Select-Boxen kopieren.
        function commandContainers(node) {
            var list = [node].concat(Array.from(node.querySelectorAll('div[cmd],form[cmd]')));
            return list.filter(function (el) {
                if (!el.matches('div[cmd],form[cmd]')) return false;
                var cmd = el.getAttribute('cmd');
                if (['set','get','attr'].indexOf(cmd)<0) return false;
                return [el].concat(Array.from(el.querySelectorAll('select[id],select[name]'))).some(function (select) {
                    return select.id==='sel_'+cmd+device || select.getAttribute('name')==='sel_'+cmd+device ||
                        select.id==='sel_'+cmd || select.getAttribute('name')==='sel_'+cmd;
                });
            });
        }
        function moveOriginal(node,target) {
            var anchor=document.createComment('MSW_EXPERIMENT_MOBILE_FHEM_SETTINGS');
            node.parentNode.insertBefore(anchor,node);
            positions.push({node:node,anchor:anchor});
            target.appendChild(node);
        }
        function relocateNativeFooter() {
            if (!dock || !commandCard) return;
            var marker=document.getElementById('msw-native-settings-end');
            if (!marker) return;
            function outsideModule(node) {
                return node && content.contains(node) && !root.contains(node) &&
                    !dock.contains(node) &&
                    !(commandCard.contains(node) && (node.nodeType===1?node:node.parentElement).closest('[cmd],.msw-help-toolbar-modern')) &&
                    !!(marker.compareDocumentPosition(node)&Node.DOCUMENT_POSITION_FOLLOWING);
            }
            function footerLabel(text) {
                text=String(text||'').trim().replace(/\s+/g,' ');
                if (/^(?:hilfe\s+(?:zu|fuer|für)|help\s+(?:for|on|about))\s+mswitch\b|^mswitch\s+(?:help|hilfe)\b/i.test(text)) return 'help';
                if (/forum\.fhem\.de/i.test(text) && /kopier|copy/i.test(text)) return 'forum';
                return '';
            }
            // Textknoten erkennen, auch wenn FHEMWEB keine eigene ID oder
            // keinen umschliessenden Container fuer die Fusszeile erzeugt.
            var matches=[];
            var walker=document.createTreeWalker(content,NodeFilter.SHOW_TEXT);
            for (var t=walker.nextNode();t;t=walker.nextNode()) {
                if (!outsideModule(t) || !footerLabel(t.nodeValue)) continue;
                var parent=t.parentElement;
                if (!parent || parent.closest('script,style,option,select,textarea,pre')) continue;
                var label=parent.closest('a,button,label') || (parent!==content && parent.childNodes.length===1 ? parent : t);
                if (outsideModule(label) && !matches.some(function(m){return m.node===label;})) {
                    matches.push({node:label,kind:footerLabel(t.nodeValue)});
                }
            }
            if (!matches.length) return;
            function ensureFooter() {
                if (!footer) {
                    footer=document.createElement('div');
                    footer.className='msw-native-footer';
                    dock.appendChild(footer);
                }
                return footer;
            }
            function safeMove(node) {
                if (!outsideModule(node)) return;
                var el=node.nodeType===1?node:node.parentElement;
                if (!el) return;
                var form=el.closest('form');
                if (form && form!==dock.closest('form') && form!==el) return;
                if (node.nodeType===1 && (el===content || el.contains(root) || el.contains(commandCard) || el.contains(dock))) return;
                moveOriginal(node,ensureFooter());
            }
            // Die Kopierauswahl wird anhand der zugehoerigen Forum-Beschriftung
            // gefunden, nie anhand eines beliebigen Selects in den Readings.
            matches.forEach(function (m) {
                if (m.kind!=='forum') return;
                var el=m.node.nodeType===1?m.node:m.node.parentElement;
                var select=null, wrapper=null;
                for (var p=el;p && p!==content && !p.contains(root) && !p.contains(commandCard) && !p.contains(dock);p=p.parentElement) {
                    var opts=Array.from(p.querySelectorAll('select')).filter(outsideModule);
                    if (opts.length===1 && !identify(p).commands && !identify(p).details &&
                        String(p.textContent||'').trim().length<800) {select=opts[0];wrapper=p;break;}
                    if (opts.length>1 || identify(p).commands || identify(p).details) break;
                }
                if (!select && m.node.nodeType===3) {
                    for (var sibling=m.node.nextSibling, count=0;sibling && count<8;sibling=sibling.nextSibling,count++) {
                        if (sibling.nodeType===3 && !String(sibling.nodeValue||'').trim()) continue;
                        if (sibling.nodeType!==1) break;
                        if (sibling.matches('br,wbr')) continue;
                        if (outsideModule(sibling) && sibling.matches('select')) {select=sibling;wrapper=sibling;}
                        break;
                    }
                }
                if (!select) {
                    var cursor=el;
                    for (var depth=0;cursor && depth<3 && cursor!==content && !select;depth++,cursor=cursor.parentElement) {
                        var next=cursor.nextElementSibling;
                        for(var i=0;next && i<4;i++,next=next.nextElementSibling) {
                            if (!outsideModule(next)) break;
                            if (next.matches('br,wbr') || !String(next.textContent||'').trim() && !next.matches('select,input')) continue;
                            if (identify(next).commands || identify(next).details) break;
                            var opts=next.matches('select')?[next]:Array.from(next.querySelectorAll('select')).filter(outsideModule);
                            if (opts.length===1) {select=opts[0];wrapper=next;break;}
                            break;
                        }
                    }
                }
                m.select=select;m.wrapper=wrapper;
            });
            matches.forEach(function(m) {
                // Behalte Beschriftung und native Auswahl in Originalreihenfolge.
                if (m.kind==='forum' && m.wrapper && m.wrapper.contains(m.node)) {
                    safeMove(m.wrapper);
                } else {
                    safeMove(m.node);
                    if (m.kind==='forum' && m.select) safeMove(m.wrapper || m.select);
                }
            });
        }
        function update() {
            if (!dock || !toolbar) return;
            var button=toolbar.querySelector('button');
            dock.classList.toggle('msw-native-settings-closed',!open);
            button.setAttribute('aria-expanded',String(open));
            var label = german ? (open?'FHEM-Einstellungen schliessen':'FHEM-Einstellungen oeffnen') :
                (open?'Close FHEM settings':'Open FHEM settings');
            button.setAttribute('aria-label',label);
            button.title=label;
        }
        function restore() {
            positions.forEach(function (p) {
                if (p.anchor.parentNode) {
                    p.anchor.parentNode.insertBefore(p.node,p.anchor);
                    p.anchor.remove();
                }
            });
            positions=[];
            if (dock) dock.remove();
            if (toolbar) toolbar.remove();
            if (commandCard) commandCard.remove();
            dock=null; toolbar=null; commandCard=null; footer=null; controls=[]; open=false;
        }
        function refreshTheme() {
            if (!dock || !toolbar) return;
            ['--msw-bg','--msw-card','--msw-ink','--msw-muted','--msw-border','--msw-accent','--msw-soft'].forEach(function (prop) {
                var value=root.style.getPropertyValue(prop);
                if (value) {dock.style.setProperty(prop,value); toolbar.style.setProperty(prop,value); if (commandCard) commandCard.style.setProperty(prop,value);}
            });
        }
        function sync() {
            if (stopped || !root.isConnected) {restore();return;}
            if (!media.matches) {restore();return;}
            if (document.readyState!=='complete') return;
            if (dock) {relocateNativeFooter();refreshTheme();return;}
            var group=locate();
            if (!group || !group.nodes.length) return;
            try {
                dock=document.createElement('div');
                dock.id='msw-native-settings-panel';
                dock.className='msw-native-settings-panel';
                dock.setAttribute('role','region');
                dock.setAttribute('aria-label',german?'FHEM-Einstellungen':'FHEM settings');
                toolbar=document.createElement('div');
                toolbar.className='msw-native-settings-toggle';
                var button=document.createElement('button');
                button.type='button';
                button.setAttribute('aria-controls',dock.id);
                // Gleiche SVG-Pfade wie MSW_CONFIG_SYSTEM_GEAR_V6, nicht das Unicode-Zahnrad.
                button.innerHTML='<svg width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M10 3h4l.6 2.5 2 .9 2.3-1.3 2 3.5-1.9 1.8v2.3l1.9 1.8-2 3.5-2.3-1.3-2 .9L14 21h-4l-.6-2.5-2-.9-2.3 1.3-2-3.5L5 13.6v-2.3L3.1 9.5l2-3.5 2.3 1.3 2-.9z"/><circle cx="12" cy="12" r="3"/></svg>';
                button.addEventListener('click',function () {open=!open;update();});
                toolbar.appendChild(button);
                group.nodes.forEach(function (node) {
                    controls=controls.concat(Array.from(node.querySelectorAll('input,select,textarea,button,output')).map(function (el) {return {el:el,form:el.form};}));
                });
                commandCard=document.createElement('div');
                commandCard.className='msw-native-command-card';
                commandCard.setAttribute('role','group');
                commandCard.setAttribute('aria-label',german?'Set, Get und Attribute':'Set, Get and attributes');
                group.parent.insertBefore(commandCard,group.nodes[0]);
                // Werkzeugleiste innerhalb des Moduls, nicht zwischen nativen FHEM-Floats.
                root.appendChild(toolbar);
                group.parent.insertBefore(dock,group.nodes[0]);
                // Nur vollstaendige native Befehls-Container abtrennen. Damit
                // bleiben Hilfe/Forum und sonstige Detaildaten im Klappbereich.
                // Keine Form-Grenze durchtrennen; unsichere Gruppen sichtbar lassen.
                group.nodes.forEach(function (node) {
                    var flags=identify(node);
                    var commandNodes=commandContainers(node);
                    var candidates=commandNodes.filter(function (el) {
                        return !commandNodes.some(function (other) {return other!==el && other.contains(el);});
                    });
                    var units=[];
                    candidates.forEach(function (el) {
                        var form=el.closest('form');
                        var unit=form && node.contains(form) && !identify(form).details ? form : el;
                        if (form && form!==unit && node.contains(form)) return;
                        if (units.indexOf(unit)<0) units.push(unit);
                    });
                    if (units.indexOf(node)>=0) {
                        moveOriginal(node,commandCard);
                        return;
                    }
                    units.forEach(function (unit) {
                        if (node.contains(unit)) moveOriginal(unit,commandCard);
                    });
                    if (identify(node).commands) {
                        // Fallback fuer unbekannte oder untrennbare native Formulare.
                        moveOriginal(node,commandCard);
                    } else {
                        moveOriginal(node,dock);
                    }
                });
                if (!commandCard.children.length) {restore();stopped=true;return;}
                // Hilfe Set/Get/Attr kompakt in derselben Karte; nur eigene Toolbar.
                var localHelp=root.parentElement.querySelector('.msw-help-toolbar-modern');
                if (localHelp && !commandCard.contains(localHelp) && !root.contains(localHelp) &&
                    localHelp.closest('form')===commandCard.closest('form')) moveOriginal(localHelp,commandCard);
                relocateNativeFooter();
                // Keine Form-Zugehoerigkeit veraendern; im Zweifel sofort zurueck.
                if (controls.some(function (c) {return c.el.form!==c.form;})) {restore();stopped=true;return;}
                refreshTheme();
                update();
            } catch (ignore) {restore();stopped=true;}
        }
        function afterLoad() {
            // Erst nach nativer Widget-Initialisierung einklappen.
            [0,200,800,1800].forEach(function (delay) {window.setTimeout(sync,delay);});
        }
        if (document.readyState==='complete') afterLoad();
        else window.addEventListener('load',afterLoad,{once:true});
        if (media.addEventListener) media.addEventListener('change',sync);
        else if (media.addListener) media.addListener(sync);
        // Sofortiger Ruecksetzpunkt fuer die laufende Seite.
        window.MSwitch_Modern_Restore_Mobile_FhemSettings=function () {stopped=true;restore();};
    })();
    // MSW_MODULMODE_MODERN: only theme and native overview, no editor hooks.
    if (root.getAttribute('data-msw-module-view') === '1') return;
    var active = null;
    var lockedTabs = new Set();
    var tabHistory = [];
    var edited = {};
    var tabs = Array.from(root.querySelectorAll('[data-msw-tab]'));
    var panels = Array.from(root.querySelectorAll('[data-msw-panel]'));
    var allLockButton = root.querySelector('[data-msw-lock-all]');
    var allDisclosureButton = root.querySelector('[data-msw-disclosure-all]');
    // Nach expliziter Sammelaktion sollen auch inaktive Bereiche ihren
    // gewaehlten Zustand beim spaeteren Tabwechsel behalten.
    var respectDisclosureState = false;
    var distributorDetails = root.querySelector('.msw-modern-distributor-details');
    var statisticsDetails = root.querySelector('.msw-modern-statistics-details');
    var statisticsContent = root.querySelector('.msw-modern-statistics-content');
    var statisticsRequest = 0;
    var statisticsPending = false;
    function statisticsText(key, german, english) {
        var label = texts[key];
        return typeof label === 'string' && label !== '['+key+']' ? label :
            (root.getAttribute('data-language') === 'de' ? german : english);
    }
    function statisticsStatus(message) {
        var status = document.createElement('span');
        status.setAttribute('role','status');
        status.textContent = message;
        statisticsContent.replaceChildren(status);
    }
    function renderStatistics(response) {
        // Originalausgabe von get DEVICE statistics: Tabellen und Auswahlfelder.
        // Der alte Renderer hat drei fehlerhafte Select-Endmarker /<select>.
        // Nur fuer diese eingebettete Ansicht korrigieren, GetFn unveraendert.
        var source = document.createElement('template');
        source.innerHTML = String(response == null ? '' : response).replace(/\/<select>/gi,'</select>');
        // Keine Attribute aus Eventnamen/Antworten (onclick, style, usw.) und
        // keinen ausfuehrbaren HTML-Code in die Seite uebernehmen.
        var supported = new Set(['TABLE','TBODY','THEAD','TFOOT','TR','TD','TH','HR','SELECT','OPTION','SPAN','BR','B','STRONG']);
        function transfer(from,to) {
            Array.from(from.childNodes).forEach(function (node) {
                if (node.nodeType === 3) {
                    to.appendChild(document.createTextNode(node.textContent));
                    return;
                }
                if (node.nodeType !== 1 || !supported.has(node.tagName)) return;
                var clean = document.createElement(node.tagName.toLowerCase());
                if (node.tagName === 'TD' || node.tagName === 'TH') {
                    if (node.hasAttribute('colspan')) clean.colSpan = node.colSpan;
                    if (node.hasAttribute('rowspan')) clean.rowSpan = node.rowSpan;
                }
                if (node.tagName === 'SELECT') {
                    var row = node.closest('tr');
                    var label = row && row.cells.length ? row.cells[0].textContent.trim() :
                        statisticsText('statistics_heading','Statistik','Statistics');
                    clean.setAttribute('aria-label',label);
                }
                transfer(node,clean);
                to.appendChild(clean);
            });
        }
        var fragment = document.createDocumentFragment();
        transfer(source.content,fragment);
        if (!fragment.textContent.trim()) {
            statisticsStatus(statisticsText('statistics_error','Statistik konnte nicht geladen werden.','Unable to load statistics.'));
            return;
        }
        statisticsContent.replaceChildren(fragment);
    }
    function refreshStatistics() {
        if (!statisticsContent || statisticsPending) return;
        var request = ++statisticsRequest;
        statisticsPending = true;
        statisticsContent.setAttribute('aria-busy','true');
        statisticsStatus(statisticsText('statistics_loading','Statistik wird geladen ...','Loading statistics ...'));
        function finish(response, failed) {
            if (request !== statisticsRequest || !statisticsPending) return;
            statisticsPending = false;
            statisticsContent.setAttribute('aria-busy','false');
            if (failed) statisticsStatus(statisticsText('statistics_error','Statistik konnte nicht geladen werden.','Unable to load statistics.'));
            else renderStatistics(response);
        }
        var timeout = window.setTimeout(function () { finish('',true); },15000);
        try {
            // FW_cmd ergaenzt wie bei den vorhandenen MSwitch-Aufrufen den CSRF-Token.
            FW_cmd(FW_root+'?cmd='+encodeURIComponent('get '+root.getAttribute('data-msw-device')+' statistics')+'&XHR=1',function (response) {
                window.clearTimeout(timeout);
                finish(response,false);
            });
        } catch (ignore) {
            window.clearTimeout(timeout);
            finish('',true);
        }
    }
    // Locks betreffen nur die Sichtbarkeit, nicht die Felder, Event-Zuordnungen
    // oder Schaltlogik. Jeder vorhandene Tab kann unabhaengig gesperrt werden.
    function availableTabs() {
        return tabs.filter(function (item) { return !item.hidden; })
            .map(function (item) { return item.getAttribute('data-msw-tab'); });
    }
    function tabAfterUnlock(closed) {
        var available = availableTabs().filter(function (name) { return name !== closed; });
        var ordered = tabHistory.filter(function (name) { return available.includes(name); });
        available.forEach(function (name) { if (!ordered.includes(name)) ordered.push(name); });
        // Bereits gesperrte Bereiche sichtbar lassen, ohne einen zusaetzlichen
        // ungesperrten Bereich zu oeffnen. Sonst zur letzten Ansicht zurueck.
        return ordered.find(function (name) { return lockedTabs.has(name); }) || ordered[0] || null;
    }
    function allTabsLocked(available) {
        return available.length > 0 && available.every(function (name) { return lockedTabs.has(name); });
    }
    function syncAllTabLock(available) {
        if (!allLockButton) return;
        var locked = allTabsLocked(available);
        allLockButton.disabled = available.length === 0;
        allLockButton.setAttribute('aria-pressed',String(locked));
        allLockButton.setAttribute('data-msw-locked',String(locked));
        var key = locked ? 'tab_unlock_all' : 'tab_lock_all';
        var hint = texts[key];
        if (typeof hint === 'string' && hint && hint !== '['+key+']') {
            allLockButton.title = hint;
            allLockButton.setAttribute('aria-label',hint);
        } else {
            allLockButton.removeAttribute('title');
            allLockButton.removeAttribute('aria-label');
        }
    }
    function toggleAllTabLocks() {
        var available = availableTabs();
        if (!available.length) return;
        var selected = available.includes(active) ? active :
            tabHistory.find(function (name) { return available.includes(name); }) || available[0];
        if (allTabsLocked(available)) {
            // Zur Einzelansicht zurueckkehren, ohne die zuletzt aktive Ansicht zu wechseln.
            lockedTabs.clear();
            activate(selected);
        } else {
            lockedTabs = new Set(available);
            activate(selected);
            // Alle Bereiche wie bei der Einzelauswahl oeffnen. Statistiken
            // werden weiterhin ausschliesslich bei aktivierter Diagnose geladen.
            if (!respectDisclosureState && available.includes('distributor') && distributorDetails) distributorDetails.open = true;
            if (available.includes('diagnosis')) {
                if (!respectDisclosureState && debugDetails) debugDetails.open = true;
                if (!respectDisclosureState && statisticsDetails) statisticsDetails.open = true;
                refreshStatistics();
            }
        }
    }
    function activate(tab) {
        var available = availableTabs();
        active = available.includes(tab) ? tab : null;
        if (active) {
            tabHistory = [active].concat(tabHistory.filter(function (name) { return name !== active; }));
        }
        function visible(name) {
            return name === active || lockedTabs.has(name);
        }
        panels.forEach(function (panel) {
            panel.classList.toggle('msw-modern-tab-off', !visible(panel.getAttribute('data-msw-panel')));
        });
        tabs.forEach(function (item) {
            var name = item.getAttribute('data-msw-tab');
            var locked = lockedTabs.has(name);
            item.setAttribute('aria-pressed', String(visible(name)));
            item.setAttribute('data-msw-locked', String(locked));
            var key = locked ? 'tab_unlock' : 'tab_lock';
            var hint = texts[key];
            if (typeof hint === 'string' && hint && hint !== '['+key+']') item.title = hint;
            else item.removeAttribute('title');
        });
        syncAllTabLock(available);
    }
    function actions() {
        return Array.from(root.querySelectorAll('.msw-modern-actions > div[t="1"][idnumber]'));
    }
    // Nur UI-Zustand, niemals Befehle, Readingwerte oder uneingespeicherte Eingaben ablegen.
    // sessionStorage trennt Browser-Tabs; der Device-/Pfadabgleich verhindert Uebernahme
    // auf ein anderes Device. Erst pagehide schreibt den Marker, nicht jeder Seitenwechsel.
    var viewDevice = root.getAttribute('data-msw-device');
    var viewKey = 'MSwitch.modern.save-view.v1';
    var saveIntent = null;
    var viewInitialized = false;
    var saveControlSelector = '#aw_trig,#aw_md,#aw_dist,#aw_dev,#aw_new_dev,[onclick*="formsubmit("]';
    // Auch unmittelbar speichernde Bedienvorgaenge im Modul erfassen.
    var quickSaveSelector = '#eventsave,#aw_addevent,#aw_md20,[onclick*="addevice("],[onclick*="deletedevice("],[onclick*="rename("]';
    function disclosureSections() {
        return Array.from(root.querySelectorAll('details[data-msw-view-key]'));
    }
    function disclosureLabel(expanded) {
        var key = expanded ? 'disclosure_collapse_all' : 'disclosure_expand_all';
        var value = texts[key];
        if (typeof value === 'string' && value && value !== '['+key+']') return value;
        if (root.getAttribute('data-language') === 'de') return expanded ? 'Alle zuklappen' : 'Alle aufklappen';
        return expanded ? 'Collapse all' : 'Expand all';
    }
    function syncAllDisclosures() {
        if (!allDisclosureButton) return;
        var sections = disclosureSections();
        var expanded = sections.length > 0 && sections.every(function (section) { return section.open; });
        var label = allDisclosureButton.querySelector('[data-msw-disclosure-label]');
        var caption = disclosureLabel(expanded);
        allDisclosureButton.disabled = !legacyReady || sections.length === 0;
        allDisclosureButton.setAttribute('data-msw-expanded',String(expanded));
        allDisclosureButton.title = caption;
        if (label) label.textContent = caption;
    }
    function toggleAllDisclosures() {
        var sections = disclosureSections();
        if (!legacyReady || !sections.length) return;
        var open = !sections.every(function (section) { return section.open; });
        respectDisclosureState = true;
        sections.forEach(function (section) { section.open = open; });
        syncAllDisclosures();
        // Kein Statistik-Abruf fuer eine inaktive Diagnose.
        if (open && statisticsDetails && (active === 'diagnosis' || lockedTabs.has('diagnosis'))) refreshStatistics();
    }
    function branchEditor(row) {
        var editRow = row.querySelector('tr[name$="-EDIT"]');
        var button = row.querySelector('input[type="button"][id$="-BUTTON"][name$="-BUTTON"]');
        if (!editRow || !button) return null;
        return {key:editRow.getAttribute('name'), button:button,
            expanded:editRow.style.display !== 'none' && !editRow.hidden};
    }
    function snapshotView() {
        var opened = disclosureSections().filter(function (details) { return details.open; })
            .map(function (details) { return details.getAttribute('data-msw-view-key'); });
        var branches = actions().map(branchEditor).filter(function (branch) { return branch && branch.expanded; })
            .map(function (branch) { return branch.key; });
        var filter = root.querySelector('#mswitch-id-filter [data-filter-id][aria-pressed="true"]');
        return {device:viewDevice,path:window.location.pathname,tab:active || 'trigger',
            opened:opened,branches:branches,filter:filter ? filter.getAttribute('data-filter-id') : null,
            lockedTabs:Array.from(lockedTabs),tabHistory:tabHistory.slice(),respectDisclosureState:respectDisclosureState};
    }
    function rememberView(maxDelay) {
        if (!viewDevice) return;
        try {
            saveIntent = {at:Date.now(),maxDelay:maxDelay,view:snapshotView()};
        } catch (ignore) { saveIntent = null; }
    }
    // Der direkte detailsraw-Aufruf setzt den Marker erst nach erfolgreicher
    // Aufbereitung des originalen Befehls, unmittelbar vor location=...
    window.MSwitch_Modern_Remember_View = function () { rememberView(20000); };
    function sameDetail(url) {
        try {
            var target = new URL(url,window.location.href);
            return target.origin === window.location.origin &&
                target.pathname === window.location.pathname &&
                target.searchParams.get('detail') === viewDevice;
        } catch (ignore) { return false; }
    }
    // Kein dauerhaftes Merken der zuletzt besuchten Ansicht. Nur ein Klick
    // auf eine echte Speichern-Funktion oder ein direkter Speicheraufruf.
    document.addEventListener('click',function (event) {
        if (!event.isTrusted) return;
        var target = event.target && event.target.closest ?
            event.target.closest('input[type="button"],input[type="checkbox"],button,a') : null;
        if (target && root.contains(target) && !target.disabled) {
            if (target.matches(saveControlSelector)) { rememberView(20000); return; }
            if (target.matches(quickSaveSelector)) { rememberView(5000); return; }
        }
        // Naechster normaler Klick (auch Navigation nach einem abgebrochenen
        // Speichern) verwirft den nicht verwendeten Marker.
        saveIntent = null;
    },true);
    root.addEventListener('change',function (event) {
        if (event.isTrusted && event.target.id === 'sort') rememberView(5000);
    },true);
    document.addEventListener('keydown',function (event) {
        if (event.key === 'F5' || (event.ctrlKey || event.metaKey) && event.key.toLowerCase() === 'r')
            saveIntent = null;
    },true);
    // Browser mit Navigation API: niemals einen anderen Zielkontext oder
    // Verlaufssprung als Speicher-Neuaufbau werten. Fallback: Abgleich beim Einlesen.
    if (window.navigation && window.navigation.addEventListener) {
        window.navigation.addEventListener('navigate',function (event) {
            if (event.navigationType === 'traverse' ||
                (!event.destination.sameDocument && !sameDetail(event.destination.url))) saveIntent = null;
        });
    }
    window.addEventListener('pagehide',function () {
        try {
            window.sessionStorage.removeItem(viewKey);
            if (!saveIntent || Date.now()-saveIntent.at > saveIntent.maxDelay) return;
            saveIntent.view.departed = Date.now();
            window.sessionStorage.setItem(viewKey,JSON.stringify(saveIntent.view));
        } catch (ignore) { /* Storage gesperrt: normaler Start. */ }
        finally { saveIntent = null; }
    });
    function consumeSavedView() {
        try {
            var raw = window.sessionStorage.getItem(viewKey);
            window.sessionStorage.removeItem(viewKey); // einmalig, auch bei Fremd-Device
            if (!raw) return null;
            var saved = JSON.parse(raw);
            var nav = window.performance && window.performance.getEntriesByType ?
                window.performance.getEntriesByType('navigation')[0] : null;
            if (nav && nav.type === 'back_forward') return null;
            var age = Date.now()-saved.departed;
            if (saved.device !== viewDevice || saved.path !== window.location.pathname ||
                !Number.isFinite(age) || age < 0 || age > 120000 ||
                !Array.isArray(saved.opened) || !Array.isArray(saved.branches)) return null;
            // Bei location.reload() bleibt der Referrer der alten Navigation
            // ggf. erhalten. Origin-only-Referrer enthaelt ebenfalls keine Device-ID.
            if (document.referrer && (!nav || nav.type !== 'reload')) {
                var previous = new URL(document.referrer,window.location.href);
                var originOnly = previous.pathname === '/' && !previous.search;
                if (previous.origin !== window.location.origin ||
                    (!originOnly && !sameDetail(previous.href))) return null;
            }
            return saved;
        } catch (ignore) { return null; }
    }
    var savedView = consumeSavedView();
    function restoreViewState(saved) {
        respectDisclosureState = !!(saved && saved.respectDisclosureState);
        var selected = saved ? saved.tab : 'trigger';
        if (!tabs.some(function (tab) { return !tab.hidden && tab.getAttribute('data-msw-tab') === selected; })) {
            var first = tabs.find(function (tab) { return !tab.hidden; });
            selected = first ? first.getAttribute('data-msw-tab') : 'trigger';
        }
        var opened = new Set(saved ? saved.opened : []);
        var expanded = new Set(saved ? saved.branches : []);
        // Original showedit nutzen, solange die Aktionskarte fuer jQuery
        // sichtbar ist. Die Felder werden nicht deaktiviert oder entfernt.
        var branches = root.querySelector('.msw-modern-branch-details');
        if (branches && legacyReady) {
            activate('actions');
            branches.open = true;
            actions().forEach(function (row) {
                var branch = branchEditor(row);
                if (branch && !branch.button.disabled && branch.expanded !== expanded.has(branch.key)) {
                    branch.button.click();
                }
            });
            refreshActionCards();
        }
        // Der bisherige farbige ID-Filter bleibt unveraendert. Nach Speichern
        // dieselbe ID auswaehlen, sofern sie weiterhin vorhanden ist.
        var filters = Array.from(root.querySelectorAll('#mswitch-id-filter [data-filter-id]'));
        var filterId = saved && saved.filter !== null ? saved.filter : 'all';
        var filter = filters.find(function (entry) { return entry.getAttribute('data-filter-id') === filterId; });
        if (!filter) filter = filters.find(function (entry) { return entry.getAttribute('data-filter-id') === 'all'; });
        if (filter && !filter.disabled && filter.getAttribute('aria-pressed') !== 'true') filter.click();
        disclosureSections().forEach(function (details) {
            var key = details.getAttribute('data-msw-view-key');
            // Der Verteiler ist beim normalen Start standardmaessig ausgeklappt.
            // Nach Speichern gilt der zuletzt gewaehlte Zustand.
            details.open = opened.has(key) || (!saved && key === 'distributor');
        });
        // Locks nur bei der vorhandenen Speicher-Wiederherstellung uebernehmen.
        // Ein normaler neuer Seitenaufruf beginnt ohne Locks.
        var available = availableTabs();
        var savedLocks = saved && Array.isArray(saved.lockedTabs) ? saved.lockedTabs :
            (saved && saved.distributorLocked === true ? ['distributor'] : []);
        lockedTabs = new Set(savedLocks.filter(function (name) { return available.includes(name); }));
        var savedHistory = saved && Array.isArray(saved.tabHistory) ? saved.tabHistory :
            (saved && saved.returnTab ? [saved.returnTab] : []);
        tabHistory = Array.from(new Set(savedHistory.filter(function (name) { return available.includes(name); })));
        activate(selected);
        syncAllDisclosures();
        // Auch eine neben einem anderen Tab wiederhergestellte Diagnose aktualisieren.
        if (active === 'diagnosis' || lockedTabs.has('diagnosis')) refreshStatistics();
    }
    // Zurueck-/Vorwaerts-Cache ist ein normaler Aufruf, kein Speichern.
    window.addEventListener('pageshow',function (event) {
        if (!event.persisted) return;
        saveIntent = null;
        consumeSavedView();
        savedView = null;
        restoreViewState(null);
    });
    function routeSelects() {
        return Array.from(root.querySelectorAll('#Distributor select[id^="ideventID"]'));
    }
    function syncBranchTitle(header, table, expanded) {
        // Eigene Develop_Affected-Vorlagen nicht automatisch umbauen.
        if (!table.classList.contains('msw-branch-editor')) return;
        var legacyButton = header.parentElement.querySelector('input[type="button"][id$="-BUTTON"][name$="-BUTTON"]');
        var title = header.querySelector('.mswitch-id-title');
        if (!legacyButton || !title) return;
        var toggle = header.querySelector('button.msw-branch-title-toggle');
        if (!toggle) {
            toggle = document.createElement('button');
            toggle.type = 'button';
            toggle.className = 'msw-branch-title-toggle';
            // Nur den eigentlichen Device-Namen umschliessen, niemals Gruppen-,
            // Umbenennungs- oder Debug-Felder. Originalspan inkl. ID-Farbe erhalten.
            title.parentNode.insertBefore(toggle,title);
            toggle.appendChild(title);
            toggle.addEventListener('click', function () {
                if (legacyButton.disabled) return;
                legacyButton.click();
                // Auch wenn showedit die Weitergabe des Clicks unterbindet.
                window.setTimeout(refreshActionCards,0);
            });
            // Alias und ID-Badge gehoeren ebenfalls zum Titel; andere Controls nicht.
            header.addEventListener('click', function (event) {
                var target = event.target;
                if (!target || !target.closest || target.closest('button,input,select,textarea,a,label,[role="button"],[contenteditable="true"]')) return;
                if (target.closest('.mswitch-id-title,.msw-modern-id-badge')) toggle.click();
            });
            header.classList.add('msw-branch-title-ready');
            // Erst nach erfolgreichem Aufbau des neuen Schalters optisch ausblenden.
            // Kein disabled/display:none: editall/closeall und showedit nutzen ihn weiter.
            legacyButton.classList.add('msw-branch-edit-proxy');
            legacyButton.tabIndex = -1;
            legacyButton.setAttribute('aria-hidden','true');
        }
        toggle.disabled = legacyButton.disabled;
        toggle.setAttribute('aria-expanded',String(expanded));
        toggle.title = expanded ? (texts.branch_collapse)
            : (texts.branch_expand);
    }
    function refreshActionCards() {
        actions().forEach(function (row) {
            var editRow = row.querySelector('tr[name$="-EDIT"]');
            var table = row.querySelector('table');
            var header = table && table.querySelector('tbody > tr:first-child > td:first-child');
            if (!header || !editRow) return;
            var expanded = editRow.style.display !== 'none' && !editRow.hidden;
            row.classList.toggle('msw-modern-expanded',expanded);
            row.classList.add('msw-modern-card-ready');
            var select = row.querySelector("select[name^='idreihe']");
            var option = select && select.options[select.selectedIndex];
            var id = select ? select.value : row.getAttribute('idnumber');
            var title = row.querySelector('.mswitch-id-title');
            var color = (option && option.getAttribute('data-mswitch-id-color')) || (title && title.style.color) || 'inherit';
            var badge = header.querySelector('.msw-modern-id-badge');
            if (!badge) {
                badge = document.createElement('span');
                badge.className = 'msw-modern-id-badge';
                header.appendChild(badge);
            }
            badge.textContent = 'ID ' + (id && id !== '0' ? id : '-');
            badge.style.color = color;
            syncBranchTitle(header,table,expanded);
        });
    }
    var legacyReady = false;
    function enrich() {
        if (legacyReady) refreshActionCards();
        var count = root.querySelector('[data-msw-count="actions"]');
        if (count) count.textContent = actions().length;
        var routes = routeSelects();
        count = root.querySelector('[data-msw-count="routes"]');
        if (count) count.textContent = routes.length;
        routes.forEach(function (select) {
            if (select.nextElementSibling && select.nextElementSibling.hasAttribute('data-msw-route')) return;
            var button = document.createElement('button');
            button.type = 'button';
            button.className = 'msw-modern-control msw-modern-route';
            button.setAttribute('data-msw-route','');
            button.textContent = texts.tab_actions;
            button.title = texts.route_title;
            button.addEventListener('click', function () {
                activate('actions');
                // Beim direkten Sprung aus dem Event-Verteiler den Zielbereich sichtbar machen.
                var branches = root.querySelector('.msw-modern-branch-details');
                if (branches) branches.open = true;
                var filter = Array.from(root.querySelectorAll('#mswitch-id-filter [data-filter-id]')).find(function (entry) {
                    return entry.getAttribute('data-filter-id') === select.value;
                });
                if (filter && !filter.disabled) filter.click();
                else {
                    var all = root.querySelector('#mswitch-id-filter [data-filter-id="all"]');
                    if (all && !all.disabled) all.click();
                    // Klassischen ID-Filter weiterbenutzen, falls dieser aktiv ist.
                    if (!all) {
                        var field = root.querySelector('[id="aw_showid1"]');
                        var trigger = root.querySelector('[id="aw_showid"]');
                        if (field && trigger && !trigger.disabled) {
                            field.value = select.value;
                            trigger.click();
                        }
                    }
                }
            });
            select.insertAdjacentElement('afterend',button);
        });
    }
    tabs.forEach(function (item) {
        item.hidden = !panels.some(function (panel) {
            return panel.getAttribute('data-msw-panel') === item.getAttribute('data-msw-tab');
        });
        item.addEventListener('click', function (event) {
            var tab = item.getAttribute('data-msw-tab');
            // Auch bei gesperrtem Verteiler kann dessen Tab den Inhalt aufklappen.
            if (event.detail > 1) return;
            if (!respectDisclosureState && tab === 'distributor' && distributorDetails) distributorDetails.open = true;
            // Gesperrte Bereiche sind bereits sichtbar. Andere Bereiche nicht
            // waehrend eines Doppelklicks ausblenden; Diagnose nur einmal laden.
            if (lockedTabs.has(tab)) return;
            activate(tab);
            if (!respectDisclosureState && tab === 'diagnosis' && debugDetails) debugDetails.open = true;
            if (tab === 'diagnosis') {
                if (!respectDisclosureState && statisticsDetails) statisticsDetails.open = true;
                refreshStatistics();
            }
        });
        item.addEventListener('dblclick', function (event) {
            event.preventDefault();
            var tab = item.getAttribute('data-msw-tab');
            if (item.hidden) return;
            if (lockedTabs.has(tab)) {
                lockedTabs.delete(tab);
                activate(active === tab ? tabAfterUnlock(tab) : active);
            } else {
                var wasActive = active === tab;
                lockedTabs.add(tab);
                activate(tab);
                if (!respectDisclosureState && tab === 'distributor' && distributorDetails) distributorDetails.open = true;
                // Beim normalen Doppelklick hat der erste Klick die Diagnose
                // schon geoeffnet. Nur bei direktem Doppelklick nachholen.
                if (tab === 'diagnosis' && !wasActive) {
                    if (!respectDisclosureState && debugDetails) debugDetails.open = true;
                    if (!respectDisclosureState && statisticsDetails) statisticsDetails.open = true;
                    refreshStatistics();
                }
            }
        });
    });
    if (allLockButton) {
        allLockButton.addEventListener('click',function () { toggleAllTabLocks(); });
    }
    if (allDisclosureButton) {
        allDisclosureButton.addEventListener('click',toggleAllDisclosures);
        disclosureSections().forEach(function (section) {
            section.addEventListener('toggle',syncAllDisclosures);
        });
        syncAllDisclosures();
    }
    root.addEventListener('click', function () {
        // showedit/editall/closeall bleiben unveraendert. Ihre Darstellung danach abgleichen.
        if (legacyReady) window.setTimeout(refreshActionCards,0);
    });
    root.addEventListener('change', function (event) {
        if (legacyReady && event.target.matches("select[name^='idreihe']")) refreshActionCards();
    });
    function noteEdit(event) {
        var field = event.target;
        if (!event.isTrusted || !field.matches('input:not([type="button"]):not([type="hidden"]),select,textarea')) return;
        // Auswahlfelder der Statistik dienen nur der Anzeige.
        if (field.closest('.msw-modern-statistics-panel')) return;
        // Suchfelder und reine Anzeigefilter sind keine Konfigurationsaenderungen.
        if (field.id === 'searchstring' || field.id === 'modtype' || field.id === 'aw_showid1' || field.id === 'sort') return;
        var section = field.closest('[data-msw-panel]');
        if (!section) return;
        var tab = section.getAttribute('data-msw-panel');
        edited[tab] = true;
        tabs.forEach(function (item) {
            if (edited[item.getAttribute('data-msw-tab')]) {
                if (!item.hasAttribute('data-msw-edited')) {
                    item.setAttribute('data-msw-edited','');
                    item.appendChild(document.createTextNode(' *'));
                }
            }
        });
        if (edited.actions) {
            var status = root.querySelector('[data-msw-edited].msw-modern-dirty');
            if (status) status.textContent = texts.edited;
        }
    }
    root.addEventListener('input',noteEdit);
    root.addEventListener('change',noteEdit);
    // Initialisierung erst nach den bestehenden MSwitch_Web.js/teststart-Aufrufen.
    // Bis dahin sind ALLE klassischen Blöcke sichtbar und initialisierbar.
    window.MSwitch_Modern_Init = function () {
        applyFhemTheme();
        legacyReady = true;
        enrich();
        if (!viewInitialized) {
            viewInitialized = true;
            restoreViewState(savedView);
            savedView = null;
        }
        syncAllDisclosures();
        var branchArea = root.querySelector('.msw-modern-actions');
        if (branchArea && typeof MutationObserver !== 'undefined') {
            var branchObserver = new MutationObserver(function (records) {
                if (records.some(function (record) {
                    return record.target.matches('tr[name$="-EDIT"],input.msw-branch-edit-proxy');
                })) refreshActionCards();
            });
            branchObserver.observe(branchArea,{subtree:true,attributes:true,attributeFilter:['style','hidden','disabled']});
        }
        // Neue Event-Verteiler aus rawcode werden weiterhin vom alten JS erzeugt.
        var distributor = root.querySelector('#Distributor');
        if (distributor && typeof MutationObserver !== 'undefined') {
            var observer = new MutationObserver(function () { enrich(); });
            observer.observe(distributor,{childList:true,subtree:true});
        }
    };
    // Auch vor dem Laden des bestehenden Scripts bleiben die Tabs bedienbar.
    enrich();
})();
</script>
MSW_MODERN_JS
    return $html;
}

####################

sub MSwitch_makeCmdHash($) {
    my $loglevel = 5;
    my ($Name) = @_;
my $hash         = $modules{MSwitch}{defptr}{$Name};
    # detailsatz in scalar laden
    my @devicedatails;   
	@devicedatails = MSwitch_Load_Details($hash);
	my %savedetails;
    for (@devicedatails) {

        #	ersetzung
		$_ =~ s/#\[sp\]/ /g;
		$_ =~ s/#\[nl\]/\n/g;
        $_ =~ s/\(DAYS\)/|/g;

        ### achtung on/off vertauscht
        ############### off

        my @detailarray = split( /#\[NF\]/, $_ );    #enthält daten 0-5 0 - name 1-5 daten 7 und9 sind zeitangaben

        my $key = '';
        $key = $detailarray[0] . "_delayatonorg";
        $savedetails{$key} = $detailarray[7];
        my $testtimestron = $detailarray[8];
        $savedetails{$key} = $detailarray[8];
        $detailarray[8]    = $testtimestron;
        $key               = $detailarray[0] . "_on";
        $savedetails{$key} = $detailarray[1];
        $key               = $detailarray[0] . "_off";
        $savedetails{$key} = $detailarray[2];
        $key               = $detailarray[0] . "_onarg";
		
		

		
		
		
		#FreeCmd-AbsCmd1_delayatonarg
		
        if ( defined $detailarray[3] && $detailarray[3] ne "" ) {
            $savedetails{$key} = $detailarray[3];
        }
        else {
            $savedetails{$key} = "";
        }
		
        $key               = $detailarray[0] . "_offarg";
        $savedetails{$key} = $detailarray[4];
        $key               = $detailarray[0] . "_delayaton";
        $savedetails{$key} = $detailarray[5];
        $key               = $detailarray[0] . "_delayatoff";
        $savedetails{$key} = $detailarray[6];
		
		
		$key               = $detailarray[0] . "_delayatonarg";
		$savedetails{$key} = $detailarray[7];
		
		#MSwitch_LOG( $Name,6,"abgelgter key > ".$key." ".__LINE__);
		#MSwitch_LOG( $Name,6,"abgelgter key inhalt> ".$detailarray[7]." ".__LINE__);
		
        $key               = $detailarray[0] . "_delayatoffarg";
        $savedetails{$key} = $detailarray[8];
		
		
		
		
        $key               = $detailarray[0] . "_timeon";
        $savedetails{$key} = $detailarray[7];
        $key               = $detailarray[0] . "_timeoff";
        $savedetails{$key} = $detailarray[8];
        $key               = $detailarray[0] . "_repeatcount";

        if ( defined $detailarray[11] && $detailarray[11] ne "" ) {
            $savedetails{$key} = $detailarray[11];
        }
        else {
            $savedetails{$key} = 0;
        }

        $key = $detailarray[0] . "_repeattime";
        if ( defined $detailarray[12] && $detailarray[12] ne "" ) {
            $savedetails{$key} = $detailarray[12];
        }
        else {
            $savedetails{$key} = 0;
        }

        $key = $detailarray[0] . "_priority";
        if ( defined $detailarray[13] ) {
            $savedetails{$key} = $detailarray[13];
        }
        else {
            $savedetails{$key} = 1;
        }

        $key = $detailarray[0] . "_id";
        if ( defined $detailarray[14] ) {
            $savedetails{$key} = $detailarray[14];
        }
        else {
            $savedetails{$key} = 0;
        }

        $key = $detailarray[0] . "_exit1";
        if ( defined $detailarray[16] ) {
            $savedetails{$key} = $detailarray[16];
        }
        else {
            $savedetails{$key} = 0;
        }

        $key = $detailarray[0] . "_exit2";
        if ( defined $detailarray[17] ) {
            $savedetails{$key} = $detailarray[17];
        }
        else {
            $savedetails{$key} = 0;
        }

        $key = $detailarray[0] . "_showreihe";
        if ( defined $detailarray[18] ) {
            $savedetails{$key} = $detailarray[18];
        }
        else {
            $savedetails{$key} = 0;
        }
        ###

        $key = $detailarray[0] . "_hidecmd";
        if ( defined $detailarray[19] ) {
            $savedetails{$key} = $detailarray[19];
        }
        else {
            $savedetails{$key} = 0;
        }
        ###

        $key = $detailarray[0] . "_comment";
        if ( defined $detailarray[15] ) {
            $savedetails{$key} = $detailarray[15];
        }
        else {
            $savedetails{$key} = '';
        }

        $key = $detailarray[0] . "_conditionon";

        if ( defined $detailarray[9] ) {

            $savedetails{$key} = $detailarray[9];
        }
        else {
            $savedetails{$key} = '';
        }
        $key = $detailarray[0] . "_conditionoff";

        if ( defined $detailarray[10] ) {

            $savedetails{$key} = $detailarray[10];
        }
        else {
            $savedetails{$key} = '';
        }

        $key = $detailarray[0] . "_repeatcondition";
        if ( defined $detailarray[20] ) {

            $savedetails{$key} = $detailarray[20];
        }
        else {
            $savedetails{$key} = '';
        }

        $key = $detailarray[0] . "_countdownon";
        if ( defined $detailarray[21] ) {

            $savedetails{$key} = $detailarray[21];
        }
        else {
            $savedetails{$key} = '';
        }

        $key = $detailarray[0] . "_countdownoff";
        if ( defined $detailarray[22] ) {

            $savedetails{$key} = $detailarray[22];
        }
        else {
            $savedetails{$key} = '';
        }

    }

    my @pass = %savedetails;
    return @pass;
}
########################################

sub MSwitch_Delete_Triggermemory($) {
    my ($hash) = @_;
    my $Name = $hash->{NAME};
    my $showevents = AttrVal( $Name, "MSwitch_generate_Events", 0 );
    if ( AttrVal( $Name, 'MSwitch_Debug', '0' ) ne "0" ) { $showevents = 1 }
    my $events    = ReadingsVal( $Name, '.Device_Events', '' );
    my $triggeron = ReadingsVal( $Name, '.Trigger_on',    'no_trigger' );
    if ( !defined $triggeron ) { $triggeron = "" }
    my $triggeroff = ReadingsVal( $Name, '.Trigger_off', 'no_trigger' );
    if ( !defined $triggeroff ) { $triggeroff = "" }
    my $triggercmdon = ReadingsVal( $Name, '.Trigger_cmd_on', 'no_trigger' );
    if ( !defined $triggercmdon ) { $triggercmdon = "" }
    my $triggercmdoff = ReadingsVal( $Name, '.Trigger_cmd_off', 'no_trigger' );
    if ( !defined $triggercmdoff ) { $triggercmdoff = "" }
    my $triggerdevice = ReadingsVal( $Name, '.Trigger_device', '' );
    delete $hash->{helper}{events};

    $hash->{helper}{events}{$triggerdevice}{'no_trigger'}   = "on";
    $hash->{helper}{events}{$triggerdevice}{$triggeron}     = "on";
    $hash->{helper}{events}{$triggerdevice}{$triggeroff}    = "on";
    $hash->{helper}{events}{$triggerdevice}{$triggercmdon}  = "on";
    $hash->{helper}{events}{$triggerdevice}{$triggercmdoff} = "on";
	
    readingsSingleUpdate( $hash, ".Device_Events", 'no_trigger', $showevents );
    my $eventhash = $hash->{helper}{events}{$triggerdevice};
    $events = "";

    for my $name ( keys %$eventhash ) {
        $name =~ s/#\[tr//ig;
        $events .= $name . '#[tr]';
    }
    chop($events);
    chop($events);
    chop($events);
    chop($events);
    chop($events);

    readingsSingleUpdate( $hash, ".Device_Events", $events, 0 );
    return;
}
###########################################################################

sub MSwitch_change_snippet($$) {
    my ( $hash, $cs ) = @_;
    my $name             = $hash->{NAME};
    my $aktsnippet       = "";
    my $aktsnippetnumber = "";

	my $stop =0;
	while  ( $cs =~ m/(.*)\[Snippet:(.*?)\](.*)/s ) 
	 
	{
        my $firstpart      = $1;
        my $snipppetnumber = $2;
        my $lastpart       = $3;
		$stop++;
		last if $stop > 20;

		if (exists $data{MSwitch}{$name}{snippet}{$snipppetnumber})
			{

				my $snippet = $data{MSwitch}{$name}{snippet}{$snipppetnumber};
				$snippet =~ s/\n//g;
				$cs = $firstpart . $snippet . $lastpart;
			}
	
		else 
		{
		my $snippet="[undefSnippet:$snipppetnumber]";
		$cs = $firstpart . $snippet . $lastpart;
		}
    }
	
	$cs =~ s/undefSnippet/Snippet/g;
    return $cs;
}

###########################################################################
sub MSwitch_Exec_Notif($$$$$) {

    #Inhalt Übergabe ->  push @cmdarray, $own_hash . ',on,check,' . $eventcopy1
    my ( $hash, $comand, $check, $event, $execids ) = @_;
    my $name = $hash->{NAME};
    my $field = "";
    return "" if ( IsDisabled($name) );
	
	#ACHTUNG
	if (!defined $event ) { $event = "";}
	MSwitch_LOG( $name, 6,"\n----------  SUB Exec_Notif ----------\n->  event: $event\n-> comand: $comand");



MSwitch_LOG( $name, 6,"akteventbridge ".($hash->{helper}{argbridge} // '') );

my $argbridge = $hash->{helper}{argbridge};

    my $protokoll = '';
    my $satz;

    if ( !$execids ) { $execids = "0" }
    my $showevents = AttrVal( $name, "MSwitch_generate_Events", 0 );
    if ( AttrVal( $name, 'MSwitch_Debug', '0' ) ne "0" ) { $showevents = 1 }

    my $debugmode      = AttrVal( $name, 'MSwitch_Debug',         "0" );
    my $expertmode     = AttrVal( $name, 'MSwitch_Expert',        "0" );
    my $delaymode      = AttrVal( $name, 'MSwitch_Delete_Delays', '0' );
    my $attrrandomtime = AttrVal( $name, 'MSwitch_RandomTime',    '' );
    my $exittest       = '';
	
	my $errors ="";
	
	if ($comand eq "on")
	{
		$exittest = "1";
	}
	
	if ($comand eq "off")
	{
		$exittest = "2";
	}

###########

	if ( AttrVal( $name, 'MSwitch_lastState', 'undef' ) ne "undef" ) { 
	my $statearg = "deviceslaststate".$comand;
	
	#### check laststate 
		my @laststates = split (" ",$data{MSwitch}{$name}{lastStates}{$statearg});
		for (@laststates) {
		my @devargs = split ("\:",$_);
		my $val =ReadingsVal( $devargs[0], $devargs[1], 'undef' );
		readingsSingleUpdate( $hash, "lastState_".$devargs[0]."_".$devargs[1], $val, $showevents );
		readingsSingleUpdate( $hash, "lastState_cmd".$exittest."_time", int(time), $showevents );
		}
	}
	
#########################	
	
    my $ekey = '';
    my $out  = '0';
	
    my $format = AttrVal( $name, 'MSwitch_Format_Lastdelay', "HH:MM:SS" );
    my $jump   = AttrVal( $name, "MSwitch_Delay_Count",      10 );

    if ( $delaymode eq '2' ) {
        MSwitch_Delete_specific_Delay( $hash, $name, $event );
    }

    if ( $delaymode eq '3' ) {
        MSwitch_Delete_Delay( $hash, $name );
    }

    my %devicedetails = MSwitch_makeCmdHash($name);
    return if ReadingsVal( $name, '.Device_Affected', 'no_device' ) eq 'no_device';

    # betroffene geräte suchen
    my @devices =
      split( /,/, ReadingsVal( $name, '.Device_Affected', 'no_device' ) );

    my $update     = '';
    my $testtoggle = '';

    # liste nach priorität ändern , falls expert

    @devices = MSwitch_priority( $hash, $execids, @devices );

    my $lastdevice;
    my @execute;
    my @timers;
    my $timercounter = 0;
    my $eventcount   = 0;

  LOOP45: for my $device (@devices) {
        $out = '0';
        if ( $expertmode eq '1' ) {
            $ekey = $device . "_exit" . $exittest;
            $out  = $devicedetails{$ekey};
        }

        if ( $delaymode eq '1' ) {
            MSwitch_Delete_Delay( $hash, $device );
        }

        my @devicesplit = split( /-AbsCmd/, $device );
        my $devicenamet = $devicesplit[0];

        # teste auf on kommando
        my $key      = $device . "_" . $comand;
        my $timerkey = $device . "_time" . $comand;

        my ( $evtparts1, $evtparts2, $evtparts3 ) = split( /:/, $event, 3 );
        my $evtfull = $event;

        if ( !defined $devicedetails{$timerkey} ) {
            $devicedetails{$timerkey} = 0;
        }

        $devicedetails{$timerkey} =~ s/\$SELF/$name/ig;
        $devicedetails{$timerkey} =~ s/\$EVENT/$event/ig;
        $devicedetails{$timerkey} =~ s/\$EVTFULL/$evtfull/ig;
        $devicedetails{$timerkey} =~ s/\$EVTPART1/$evtparts1/ig;
        $devicedetails{$timerkey} =~ s/\$EVTPART2/$evtparts2/ig;
        $devicedetails{$timerkey} =~ s/\$EVTPART3/$evtparts3/ig;

        # setmagic ersetzung

        my $x = 0;
        while ( $devicedetails{$timerkey} =~
            m/(.*)\[([a-zA-Z0-9._\$]{1,50})\:([a-zA-Z0-9._\$]{1,50})\](.*)/ )
        {
            $x++;    # notausstieg notausstieg
            last if $x > 20;    # notausstieg notausstieg
            my $firstpart   = $1;
            my $lastpart    = $4;
            my $readingname = $3;
            my $devname     = $2;
            my $setmagic    = ReadingsVal( $devname, $readingname, 0 );
            $devicedetails{$timerkey} = $firstpart . $setmagic . $lastpart;
        }

MSwitch_LOG( $name,6,"firsttimerkeyorg > ".$devicedetails{$timerkey}.__LINE__);

#my $orgtimer =$devicedetails{$timerkey};


        $devicedetails{$timerkey} =
          timetoseconds( $name, $devicedetails{$timerkey} );
		  
		
		  
		  
		  
		  
		  
		  
		  
		  
		  
        if ( !defined $devicedetails{$timerkey} ) {
            $devicedetails{$timerkey} = 0;
        }
        if ( $devicedetails{$timerkey} =~ m/{.*}/ ) {
            {
                no warnings;
                $devicedetails{$timerkey} = eval $devicedetails{$timerkey};
            }
            $devicedetails{$timerkey} =
              timetoseconds( $name, $devicedetails{$timerkey} );
        }

        elsif ( $devicedetails{$timerkey} =~ /^-?\d+(?!\.\d+)?$/ ) {

        }
        else {
            $devicedetails{$timerkey} = 0;
        }

        # teste auf condition
        # antwort $execute 1 oder 0 ;

        my $conditionkey = $device . "_condition" . $comand;
		
		
		if ( $devicedetails{$key} eq "no_action" )
			{
				$conditionkey = $device . "_condition" . $comand;
                my $execute =MSwitch_checkcondition( $devicedetails{$conditionkey},$name, $event );
                if ( $execute eq 'true' ){
				if ( $out eq '1' ) {
                        #abbruchbefehl erhalten von $device
                        MSwitch_LOG( $name, 6, "-> Abbruchbefehl erhalten von ". $device . " ");
                        $lastdevice = $device;
                        last LOOP45;
                    }
				}
			}
		
		
        if ( $devicedetails{$key} ne "" && $devicedetails{$key} ne "no_action" )
        {
            my $cs = '';
			
			
			MSwitch_LOG( $name, 6,"cs: > $cs".__LINE__);
			
			
			
			
            if ( $devicenamet eq 'FreeCmd' ) {
                $cs = "$devicedetails{$device.'_'.$comand.'arg'}";
                $cs = MSwitch_change_snippet( $hash, $cs );
                $hash->{helper}{aktevent} = $event;
				
				
	##### ACHTUNG ######			
				#MSwitch_LOG( $name,6,"aufruf freecmd: > ".__LINE__);
                $cs = MSwitch_makefreecmd( $hash, $cs );
                delete $hash->{helper}{aktevent};
                #variableersetzung erfolgt in freecmd
            }
            else {
                $cs =
"$devicedetails{$device.'_'.$comand} $devicedetails{$device.'_'.$comand.'arg'}";


MSwitch_LOG( $name, 6,"cs: > $cs".__LINE__);

                $cs = MSwitch_change_snippet( $hash, $cs );
                my $pos = index( $cs, "[FREECMD]" );
                if ( $pos >= 0 ) {
                    $hash->{helper}{aktevent} = $event;
				MSwitch_LOG( $name, 6,"aufruf freecmdonly: > ".__LINE__);

                    $cs = MSwitch_makefreecmdonly( $hash, $cs );
                    delete $hash->{helper}{aktevent};
                }
                else {
                    $cs = "set $devicenamet " . $cs;
                }
            }

MSwitch_LOG( $name, 6,"cs1: > $cs".__LINE__);
            #Variabelersetzung
            if (   $devicedetails{$timerkey} eq "0" || $devicedetails{$timerkey} eq "" )
            {
				
				
				
				
				
                # teste auf condition
                # antwort $execute 1 oder 0 ;
                $conditionkey = $device . "_condition" . $comand;
                my $execute =
                  MSwitch_checkcondition( $devicedetails{$conditionkey},
                    $name, $event );
                $testtoggle = 'undef';
				
	MSwitch_LOG( $name, 6,"cs2: > $cs".__LINE__);			
                if ( $execute eq 'true' ) 
				{
                    $lastdevice = $device;
                    $testtoggle = $cs;
                    #############
                    my $toggle = '';
                    if ( $cs =~ m/set (.*)(MSwitchtoggle)(.*)/ ) 
					{
                        $toggle = $cs;
                        $cs = MSwitch_toggle( $hash, $cs );
                    }

                    # neu
                    $devicedetails{ $device . '_repeatcount' } = 0
                      if !defined $devicedetails{ $device . '_repeatcount' };
                    $devicedetails{ $device . '_repeattime' } = 0
                      if !defined $devicedetails{ $device . '_repeattime' };

                    my $x = 0;
                    while ( $devicedetails{ $device . '_repeatcount' } =~ m/\[(.*)\:(.*)\]/ )
                    {
                        $x++;    # exit
                        last if $x > 20;    # exit
                        my $setmagic = ReadingsVal( $1, $2, 0 );
                        $devicedetails{ $device . '_repeatcount' } = $setmagic;
                    }

                     $x = 0;
                    while ( $devicedetails{ $device . '_repeattime' } =~ m/\[(.*)\:(.*)\]/ )
                    {
                        $x++;               # exit
                        last if $x > 20;    # exit
                        my $setmagic = ReadingsVal( $1, $2, 0 );
                        $devicedetails{ $device . '_repeattime' } = $setmagic;
                    }

                    if ( $devicedetails{ $device . '_repeatcount' } ne "undefined" && $devicedetails{ $device . '_repeattime' } ne"undefined" )
                    {

						if ( $devicedetails{ $device . '_repeatcount' } =~ m/[a-zA-Z]/s )
							{
								
								MSwitch_LOG( $name, 0,"Device $name -> Fehler in der Repeatangabe ".$devicedetails{ $device . '_repeatcount' } );
								
								$devicedetails{ $device . '_repeatcount' } = 0;
							}

                        if ( $devicedetails{ $device . '_repeatcount' } eq "" )
							{
								$devicedetails{ $device . '_repeatcount' } = 0;
							}
                        if ( $devicedetails{ $device . '_repeattime' } eq "" ) 
							{
								$devicedetails{ $device . '_repeattime' } = 0;
							}

                        if (   $expertmode eq '1' && $devicedetails{ $device . '_repeatcount' } > 0)
							{
								my $i;
								for ($i = 1 ;$i <= $devicedetails{ $device . '_repeatcount' } ;$i++ )
								{
									$cs =~ s/\n/#[MSNL]/g;
									my $msg2 = $cs . "|" . $name;
									if ( $toggle ne '' ) 
										{
											$msg2 = $toggle . "|" . $name;
										}
									my $timecond =
									  gettimeofday() +
									  ( ( $i + 1 ) *
										  $devicedetails{ $device . '_repeattime' }
									  );
									$msg2 .= "|[TIMECOND]|$device|$comand";
									MSwitch_LOG( $name, 6,"-> Befehlswiederholungen gesetzt: $timecond");
									my $timerset = "[REPEATER][NUMBER$timercounter]$msg2";
									$timers[$timercounter] = $timecond;
									push( @execute, $timerset );
									$timercounter++;

									if ( $out eq '1' ) 
										{
											$lastdevice = $device;
											last LOOP45;
										}
								}
							}

                        $cs =~ s/#\[MSNL\]/\n/g;

                    }
		MSwitch_LOG( $name, 6,"cs3: > $cs".__LINE__);				
		
					
					
                    my $todec = $cs;
									
					if ( AttrVal( $name, 'MSwitch_CMD_processing', $cmdprocessing ) eq "block" ) {						
						$hash->{helper}{aktevent} = $event;
						$cs = MSwitch_dec( $hash, $cs );
						delete $hash->{helper}{aktevent};
					}
					
					
				MSwitch_LOG( $name, 6,"cs3a: > $cs".__LINE__);	
					
                    if ( $cs =~ m/(^set.*)(\{.*\}$)/ ) {
                        my $exec = $2;
                        {
                            no warnings;
                            $exec = eval $exec;
								if ($exec eq "")
								{
								$exec = $2;
								}
                        }
                        $cs = $1 . $exec;
                    }
					
					
		MSwitch_LOG( $name, 6,"cs5: > $cs".__LINE__);				

                    ############################
                    if ( $cs =~ m/{.*}/ ) 
					{
                        $cs =~ s/\[SR\]/\|/g;
                        push( @execute, $cs );
                        if ( $out eq '1' ) 
						{
                            MSwitch_LOG( $name, 6, "-> Abbruchbefehl ehalten von: ". $device . " \n" );
                            $lastdevice = $device;
                            last LOOP45;
                        }

                    }
                    else 
					{
                        MSwitch_LOG( $name, 6,"-> finaler Befehl auf Ausführungsstapel geschoben:\n$cs ".__LINE__);
						
						
						
							#MSwitch_LOG( $name, 6,"cs4: > $cs".__LINE__);	




                        push( @execute, $cs );
                        if ( $out eq '1' ) 
						{
                            MSwitch_LOG( $name, 6, "-> Abbruchbefehl ehalten von: ". $device . " \n" );
                            $lastdevice = $device;
                            last LOOP45;
                        }
                    }
                }
            }
            else {
				
				
				#MSwitch_LOG( $name, 6,  "-> STARTKEY1: ".$devicedetails{$timerkey} );
				
				
                if (   $attrrandomtime ne ''
                    && $devicedetails{$timerkey} eq '[random]' )
                {
                    MSwitch_LOG( $name, 6, "-> setze zufälligen Timer");
                    $devicedetails{$timerkey} =
                      MSwitch_Execute_randomtimer($hash);
                }
                elsif ($attrrandomtime eq ''
                    && $devicedetails{$timerkey} eq '[random]' )
                {

                    MSwitch_LOG( $name, 6, "-> setze zufälligen Timer 0 - Attr nicht definiert " );
                    $devicedetails{$timerkey} = 0;
                }

                ###################################################################################

                my $timecond     = gettimeofday() + $devicedetails{$timerkey};
                my $delaykey     = $device . "_delayat" . $comand;
                my $delayinhalt  = $devicedetails{$delaykey};
                my $delaykey1    = $device . "_delayat" . $comand . "arg";
				
				
#MSwitch_LOG( $name, 6,  "->gesuchter key delaykey1: ".$delaykey1 );
#MSwitch_LOG( $name, 6,  "-> Inhalt: ".$devicedetails{$delaykey1});

				
                my $teststateorg = $devicedetails{$delaykey1};


#MSwitch_LOG( $name, 6,  "-> teststateorg: ".$teststateorg );
#MSwitch_LOG( $name, 6,  "-> delayinhalt: ".$delayinhalt );
#MSwitch_LOG( $name, 6,  "-> delaykey1: ".$delaykey1 );





MSwitch_LOG( $name, 6,"cs4: > $cs".__LINE__);				
#MSwitch_LOG( $name, 6,"todec4: > $todec".__LINE__);	


                $conditionkey = $device . "_condition" . $comand;
                my $execute = "true";

                if ( $delayinhalt ne "delay2" && $delayinhalt ne "at02" ) {
                    $execute =
                      MSwitch_checkcondition( $devicedetails{$conditionkey},
                        $name, $event );
                }

#MSwitch_LOG( $name, 6,  "-> STARTKEY2: ".$devicedetails{$timerkey} );

                if ( $execute eq "true" ) 
				{
				#MSwitch_LOG( $name, 6,  "" );	
				#MSwitch_LOG( $name, 6,  "-> delayinhalt: ".$delayinhalt );
				#MSwitch_LOG( $name, 6,  "-> STARTKEY3: ".$devicedetails{$timerkey} );	
					
					
                    if ( $delayinhalt eq 'at0' || $delayinhalt eq 'at1' ) 
					{

                         MSwitch_LOG( $name, 6,  "-> setze Verzögerung1 $teststateorg" );

						# teststateorg muss time im zeitformat xx:xx:xx enzhalten !
					
                        $timecond =MSwitch_replace_delay( $hash, $teststateorg );
                        $devicedetails{$timerkey} = $timecond;
                        $timecond = gettimeofday() + $timecond;
                    }

                    if ( $delayinhalt eq 'at1' || $delayinhalt eq 'delay0' ) 
					{
                        $conditionkey = "nocheck";
                    }

                    $cs =~ s/,/##/g;
                    $cs =~ s/\n/#[MSNL]/g;
                    my $msg2 =
                        $cs . "#[tr]"
                      . $name . "#[tr]"
                      . $conditionkey . "#[tr]"
                      . $event . "#[tr]"
                      . "TIMECOND#[tr]"
                      . $device . "#[tr]"
                      . $comand;

                    $testtoggle = 'undef';
                    MSwitch_LOG( $name, 6,  "-> setze Verzögerung2 $timecond" );
					
					MSwitch_LOG( $name, 6,  "-> KEY2: ".$devicedetails{$timerkey} );
					
					
					
					
					

#################################################################

                    my $savename = "not_defined";

                    if ( $expertmode eq '1' ) {
                        my $sek      = $devicedetails{$timerkey};
                        my $h        = int( $sek / 3600 );
                        my $rest     = $sek % 3600;
                        my $min      = int( $rest / 60 );
                        my $sekunden = $rest % 60;

                        $h        = sprintf( "%2.2d", $h );
                        $min      = sprintf( "%2.2d", $min );
                        $sekunden = sprintf( "%2.2d", $sekunden );
                        $format =~ s/HH/$h/g;
                        $format =~ s/MM/$min/g;
                        $format =~ s/SS/$sekunden/g;
                        $format =~ s/ss/$sek/g;






                        if ( exists $data{MSwitch}{$name}{setdata}{last_cmd}
                            && $data{MSwitch}{$name}{setdata}{last_cmd} eq
                            "cmd_1" )
                        {
                            $field = "_countdownon";
                        }
                        if ( exists $data{MSwitch}{$name}{setdata}{last_cmd}
                            && $data{MSwitch}{$name}{setdata}{last_cmd} eq
                            "cmd_2" )
                        {
                            $field = "_countdownoff";
                        }




# MSwitch_LOG( $name, 6,"jump1: $jump");
# MSwitch_LOG( $name, 6,"devicedetails: $devicedetails{ $device . $field }");
# MSwitch_LOG( $name, 6,"device: $device");
# MSwitch_LOG( $name, 6,"field: $field");
# MSwitch_LOG( $name, 6,"jump1: $jump");
# MSwitch_LOG( $name, 6,"data: $data{MSwitch}{$name}{setdata}{last_cmd}");
# MSwitch_LOG( $name, 6,"jump1: $jump");




                        if ( defined $devicedetails{ $device . $field }
                            && $devicedetails{ $device . $field } ne "" )
                        {

                            my $counternumber = 0;
                            $savename = $devicedetails{ $device . $field } . "_"
                              . $counternumber;


$savename= MSwitch_dec($hash,$savename);

                            ## prüde timername auf bereits laufend
                            while ( exists $hash->{helper}{countdown}{$savename}
                                && $hash->{helper}{countdown}{$savename} != 0 )
                            {
                                $counternumber++;
                                $savename =
                                    $devicedetails{ $device . $field } . "_"
                                  . $counternumber;
								  
								  $savename= MSwitch_dec($hash,$savename);
                                last if $counternumber > 20;    # notausstieg
                            }
							
							

							$showevents = MSwitch_checkselectedevent( $hash, "lastsetting_delay_ident" );
							readingsSingleUpdate( $hash, "lastsetting_delay_ident", $savename,$showevents );

							$showevents = MSwitch_checkselectedevent( $hash, "lastsetting_delay_cmd" );
                            readingsSingleUpdate( $hash, "lastsetting_delay_cmd",$data{MSwitch}{$name}{setdata}{last_cmd},$showevents );
							$showevents = MSwitch_checkselectedevent( $hash, "lastsetting_delay_time" );
                            readingsSingleUpdate( $hash, "lastsetting_delay_time", $format,$showevents );

						#}


#	MSwitch_LOG( $name, 6,"jump2: $jump");





                            if ( $jump > 0 ) {
                                $hash->{helper}{countdown}{$savename} = $sek;
								
								$showevents = MSwitch_checkselectedevent( $hash, $savename );
                                readingsSingleUpdate( $hash, $savename, $format,$showevents );

                                if ( !exists $hash->{helper}{countdownstatus} )
                                {
                                    $hash->{helper}{countdownstatus} =
                                      "inaktiv";
                                }

                                if ( $hash->{helper}{countdownstatus} eq
                                    "aktiv" )
                                {
                                    # hole zeit der nächsten ausführung
                                    my $nexttime =
                                      $hash->{helper}{countdownnexttime};
                                    my $akttime  = gettimeofday();
                                    my $nextjump = int( $nexttime - $akttime );
                                    my $diff     = $jump - $nextjump;

                                    my $ctime = $sek + $diff;
                                    $hash->{helper}{countdown}{$savename} =
                                      $ctime;

                                }

                                if ( $hash->{helper}{countdownstatus} ne
                                    "aktiv" )
                                {
                                    #aktiviere countdown;
                                    $hash->{helper}{countdownstatus} = "aktiv";
                                    my $timecond = gettimeofday() + $jump;
                                    my $msg      = "$name|$timecond";
                                    $hash->{helper}{countdownnexttime} =
                                      $timecond;
                                    InternalTimer( $timecond,
                                        "MSwitch_Countdown_new", $msg );
                                }
                            }
                        }
						
						
						
						
						
						
						
						
						
						
						
						
						
						

                    }

                    # savename festlegen !
                    my $timerset =
                      "[TIMER][NAME_$savename][NUMBER_$timercounter]$msg2";
                    $timers[$timercounter] = $timecond;
                    push( @execute, $timerset );
                    $timercounter++;

                    if ( $out eq '1' ) {

                        #abbruchbefehl erhalten von $device
                        MSwitch_LOG( $name, 6, "-> Abbruchbefehl erhalten von ". $device . " ");
                        $lastdevice = $device;
                        last LOOP45;
                    }
                }
            }
        }
        if ( $testtoggle ne '' && $testtoggle ne 'undef' ) {
            $satz .= $testtoggle . ',';
        }
    }

    my $fullstring = join( '[|]', @execute );
    my $msg;

    MSwitch_LOG( $name, 6, "-> Ausführung Befehlsstapel ".__LINE__ );
	MSwitch_LOG( $name, 6, "-> ____________________________________________________ ".__LINE__ );
	#MSwitch_LOG( $name, 6,"cs4: > $cs".__LINE__);	
	MSwitch_LOG( $name, 6, "->FULLSTR $fullstring ".__LINE__ );
	MSwitch_LOG( $name, 6, "->HASH  ".($hash->{helper}{lastexecute} // '')." ".__LINE__ );
	MSwitch_LOG( $name, 6, "-> ____________________________________________________ ".__LINE__ );
	MSwitch_LOG( $name, 6, "-> ____________________________________________________ ".__LINE__ );





    # if (   defined $fullstring
        # && exists $hash->{helper}{lastexecute}
        # && AttrVal( $name, 'MSwitch_Switching_once', 0 ) == 1
        # && $fullstring eq $hash->{helper}{lastexecute} )
    # {
        # MSwitch_LOG( $name, 6,"-> Ausfuehrung Befehlsstapel abgebrochen - Stapel wurde bereits ausgeführt (MSwitch_Switching_onc)".__LINE__ );
    # }
	
	
	if (   defined $fullstring
    && exists $hash->{helper}{lastexecute}
    && AttrVal( $name, 'MSwitch_Switching_once', 0 ) == 1
    && join('[|]', sort map { s/^\s+|\s+$//gr } split(/\[\|\]/, $fullstring))
       eq
       join('[|]', sort map { s/^\s+|\s+$//gr } split(/\[\|\]/, $hash->{helper}{lastexecute}) ) )
{
    MSwitch_LOG( $name, 6,"-> Ausfuehrung Befehlsstapel abgebrochen - Stapel wurde bereits ausgeführt (MSwitch_Switching_once)".__LINE__ );
}
	
	
	
	
    else 
	{
         MSwitch_LOG( $name, 6,"-> anzahl vorhandener Befehle : ".@execute );
        for my $device (@execute) {

            next if $device eq "";
            next if $device eq " ";
            next if $device eq "  ";

            if ( $debugmode eq '2' ) {
                MSwitch_LOG( $name, 6, "-> nicht Ausgefuehrter (Debug2) Befehl: $device" );
                next;
            }
            else {
            }

            if ( $device =~ m/\[REPEATER\].*/ ) {
                MSwitch_LOG( $name, 6, "-> Repeaterhandling: $device");
                $device =~ m/\[NUMBER(.*?)](.*)/;
                my $number = $1;
                my $string = $2;
                $string =~ s/#\[MSNL\]/\n/g;
                my $timecondition = $timers[$number];
                $string =~ s/\[TIMECOND\]/$timecondition/g;
                MSwitch_LOG( $name, 6, "-> setze Repeat: $string L:");
                $hash->{helper}{repeats}{$timecondition} = "$string";
                InternalTimer( $timecondition, "MSwitch_repeat", $string );
                next;
            }

            if ( $device =~ m/\[TIMER\].*/ ) {
				
				 $device = MSwitch_dec($hash,$device);
				
				
				
                $device =~ m/\[NAME_(.*?)_\d/;
                my $identifier = $1;
				
				#MSwitch_dec($$)
				#$identifier = MSwitch_dec($hash,$1);
				
#[TIMER][NAME_[$SELF:EVTPART1]_0][NUMBER_0]set MSwitch_Self exec_cmd_1 ID 1 [$SELF:EVTPART1[tr]LampenLimit#[tr]MSwitch_Self-AbsCmd1_conditionon#[tr]Wandlampe_Wohnen:state:on#[tr]TIMECOND#[tr]MSwitch_Self-AbsCmd1#[tr]on L:

#[$SELF:EVTPART1 L:
				
				MSwitch_LOG( $name, 6, "->>>>>> device: $device L:");
				MSwitch_LOG( $name, 6, "->>>>>> identifier: $identifier L:");
				
				
				
                $device =~ m/\[NUMBER_(.*?)](.*)/;
                my $number = $1;
                my $string = $2;
                $string =~ s/#\[MSNL\]/\n/g;

                my $timecondition = $timers[$number];
                $string =~ s/TIMECOND/$timecondition/g;
                #################### new#

                my @delaydetails = split( /#\[tr\]/, $string );

                $hash->{helper}{delaydetails}{$timecondition}{name} =$identifier;
                $hash->{helper}{delaydetails}{$timecondition}{cmd} =$delaydetails[0];
                $hash->{helper}{delaydetails}{$timecondition}{device} =$delaydetails[1];
                $hash->{helper}{delaydetails}{$timecondition}{number} = $number;
                $hash->{helper}{delaydetails}{$timecondition}{check} =$delaydetails[2];
                $hash->{helper}{delaydetails}{$timecondition}{Indikator} =$delaydetails[3];
                $hash->{helper}{delaydetails}{$timecondition}{cmdzweig} =$delaydetails[5];
                $hash->{helper}{delaydetails}{$timecondition}{state} =$delaydetails[6];

$hash->{helper}{delaydetails}{$timecondition}{arg} =$timecondition . "-" . $delaydetails[1];
                ####################
				
				MSwitch_LOG( $name, 6, "-> setze delay: $timecondition L:");
				
				MSwitch_LOG( $name, 6, "-> $timecondition - $delaydetails[1]");
				
				
				
				
                InternalTimer( $timecondition, "MSwitch_Restartcmdnew",
                    $timecondition . "-" . $delaydetails[1] );
                next;
            }

            $msg .= $device . ";";



				#MSwitch_LOG( $name, 6, "-> device: $device L:");




##############################################################
############### achtung evtll ungewollte aktionen 
##############################################################

	 # perlcodiert
	# my $errors ="";	
	
	
	
	
	
           if ( $device =~ m/^\{/ ) 
		{
			   
			   $device = MSwitch_dec( $hash, $device );
			   MSwitch_LOG( $name, 6,"aufruf freecmd: > ".__LINE__);

               $device = MSwitch_makefreecmd( $hash, $device );
				
			MSwitch_LOG( $name, 6,"Perlcodierung erkannt " . __LINE__ );		
			MSwitch_LOG( $name, 6,"---$device----" . __LINE__ ); 	   
			   
                {
                    no warnings;
                    eval($device);
                }
                if ( $@ and $@ ne "OK" ) 
				{
                    MSwitch_LOG( $name, 1,"$name MSwitch_Set: ERROR $device: $@ " . __LINE__ );
					MSwitch_LOG( $name, 6,"!!!!!!!!!!!!!!!!\nERROR $name $device: $@ " . __LINE__ ."\n!!!!!!!!!!!!!!!!");		
                }
            }
            else 
			{
                my $deepsafe = "undef";
                $deepsafe = "set $name " . $hash->{helper}{deepsave} if exists $hash->{helper}{deepsave};

                if (
                    (
                           $deepsafe eq "set $name off"
                        || $deepsafe eq "set $name on"
                    )
                    && (   $device eq "set $name off "
                        || $device eq "set $name on " )
                  )
                {

                    fhem("$device");
                    MSwitch_LOG( $name, 6,
"!!! bevorstehende DEEPRECURSION erkannt.\n   LOOP wird unterbrochen.\n   Die Einhaltung der Befehlsreihenfolge kann nicht Gewährleistet werden.\n   Befehl:$device wird neu gestaret."
                    );
                    next;
                }
                else 
				{
					
		# fhemcodiert

			
			if ( AttrVal( $name, 'MSwitch_CMD_processing', $cmdprocessing ) eq "block" )
			{			
					MSwitch_LOG( $name, 6,"execute command BLOCKMODE-> $device " . __LINE__ ."\n");	
                    $errors = AnalyzeCommandChain( undef, $device );
			}
					
			if ( AttrVal( $name, 'MSwitch_CMD_processing', $cmdprocessing ) eq "line" )
			{		
			
			$msg ="";
			$hash->{helper}{aktevent} = $event;
				MSwitch_LOG( $name, 6,"$name -> execute command LINEMODE-> $device " . __LINE__ );		
				my @lines = split( /;/, $device );	
				MSwitch_LOG( $name, 6,"$name -> LINES-> \n\n@lines\n\n" . __LINE__ );	

				
				 for my $einzelline (@lines) 
				 {
		
					$einzelline =~ s/\n//g;
					if ($einzelline eq "" )
					{
					MSwitch_LOG( $name, 6,"$name -> leerzeile übersprungen -> $einzelline " . __LINE__ );	
					next;
					}
					
					MSwitch_LOG( $name,6,"$name -> LINE -> $einzelline " . __LINE__ );		
					
					$einzelline = MSwitch_dec( $hash, $einzelline );
				
					MSwitch_LOG( $name, 6,"$name -$errors- -> LINEfromDEC -> $einzelline " . __LINE__ );	
					
					my $ret = AnalyzeCommandChain( undef,$einzelline );
	
					if (defined $ret)
					{
					$errors.= $ret;
					}
					
					$msg.=$einzelline.";";
				 }
				 
			delete $hash->{helper}{aktevent};
	delete $hash->{helper}{argbridge};
			
			}
	
			if ( defined($errors) and $errors ne "OK" and $errors ne "" )
				{
                        if ( $device =~ m/^get.*/ ) 
						{
                            MSwitch_PerformGetRequest( $hash, $errors );
                        }
                        else 
						{
						MSwitch_LOG( $name, 6,"\n! CommandAnswer $name $device $errors " . __LINE__ ."\n");	
						if ($errors eq "Executing the update the background.")
							{
							asyncOutput( $hash->{CL},"<html><center><br>Update laeuft im Hintergrund<br>Modul wird in 10 Sekunden neu geladen,Fhemneustart wird empfohlen.</html>");
							}
						}
                 }
		
                }
            }
        }

        if ( defined $msg && length($msg) > 100 ) {
            $msg = substr( $msg, 0, 100 ) . '....';
        }
		$showevents = MSwitch_checkselectedevent( $hash, "last_exec_cmd" );
        readingsSingleUpdate( $hash, "last_exec_cmd", $msg, $showevents )
          if defined $msg;

        if ( @execute > 0 ) {
            $hash->{helper}{lastexecute} = $fullstring;
        }
        else {
        }
    }
    return $satz;
}
####################

sub MSwitch_checkcondition($$$) {

    my ( $condition, $name, $event ) = @_;
    my $conditionorg = $condition;
    my $hash         = $modules{MSwitch}{defptr}{$name};
    my $answer;

    # abbruch bei leerer condition
    if ( !defined($condition) ) { return 'true'; }
    if ( $condition eq '' )     { return 'true'; }
	MSwitch_LOG( $name, 6,"\n----------  SUB MSwitch_checkcondition ----------");
	
	
	
	MSwitch_LOG( $name, 6,"condition: $condition ");
	
	
	$condition =~ s/#\[dp\]/:/g;
	$condition =~ s/#\[sp\]/ /g;

    ############# prüfe klammerfehler

    my $anzahlk1 = $condition =~ tr/{//;
    my $anzahlk2 = $condition =~ tr/}//;

    if ( $anzahlk1 ne $anzahlk2 ) {
        $hash->{helper}{conditioncheck} = "Klammerfehler";
        return "false";
    }

    $anzahlk1 = $condition =~ tr/(//;
    $anzahlk2 = $condition =~ tr/)//;

    if ( $anzahlk1 ne $anzahlk2 ) {
        $hash->{helper}{conditioncheck} = "Klammerfehler";
        return "false";
    }

    $anzahlk1 = $condition =~ tr/[//;
    $anzahlk2 = $condition =~ tr/]//;

    if ( $anzahlk1 ne $anzahlk2 ) {
        $hash->{helper}{conditioncheck} = "Klammerfehler";
        return "false";
    }

    my $we = AnalyzeCommand( 0, '{return $we}' );
    my $time = int(time);

    my $timecondtest = localtime;
    my $timestamp    = $timecondtest;

    $timestamp =~ s/\s+/ /g;

    my ( $tday, $tmonth, $tdate, $tn, $time1 ) = split( / /, $timestamp );
    my ( $HH, $MM, $SS ) = split( /:/, $tn );

    $timestamp = timelocal( $SS, $MM, $HH, $tdate, $tmonth, $time1 );

    ##############################

    my ( $sec, $min, $hour, $mday, $month, $year, $wday, $yday, $isdst ) =
      localtime( gettimeofday() );
    $month++;
    $year += 1900;
    $wday = 7 if $wday == 0;
    my $hms = AnalyzeCommand( 0, '{return $hms}' );
    my $attrrandomnumber = AttrVal( $name, 'MSwitch_RandomNumber', '' );
    if ( $attrrandomnumber ne '' ) {
        MSwitch_Createnumber($hash);
    }
    my $debugmode = AttrVal( $name, 'MSwitch_Debug', "0" );

    my $finalstring  = "";
    my $finalstring1 = "";
    my $finalstring2 = "";
    my $field        = "";
    my $SELF         = $name;
    my $searchstring;

    ###########################
    my ( $evtparts1, $evtparts2, $evtparts3 ) = split( /:/, $event, 3 );
    my $evtfull = $event;
    ###############################

    # ersetzung snippet
	
	$condition = MSwitch_change_snippet($hash,$condition);

    # ersetzungen

    $condition =~ s/ AND / && /ig;
    $condition =~ s/ OR / || /ig;
    $condition =~ s/ = / == /ig;
    $condition =~ s/\$year|\[YEAR\]/$year/g;
    $condition =~ s/\$month|\[MONTH\]/$month/g;
    $condition =~ s/\$day|\[DAY\]/$mday/g;
    $condition =~ s/\$yday|\[YDAY\]/$yday/g;
    $condition =~ s/\$wday|\[WDAY\]/$wday/g;
    $condition =~ s/\$min|\[MIN\]/$min/g;
    $condition =~ s/\$hour|\[HOUR\]/$hour/g;
    $condition =~ s/\$hms|\[HMS\]/$hms/g;
    $condition =~ s/\$timestamp/$timestamp/g;
    $condition =~ s/\$time/$time/g;
    $condition =~ s/\$NAME/$name/ig;
    $condition =~ s/\$SELF/$name/ig;
	
	
	
	
    $condition =~ s/\:\$EVENT/:$event/ig;
    $condition =~ s/\:\$EVTFULL/:$evtfull/ig;
    $condition =~ s/\:\$EVTPART1/:$evtparts1/ig;
    $condition =~ s/\:\$EVTPART2/:$evtparts2/ig;
    $condition =~ s/\:\$EVTPART3/:$evtparts3/ig;

     $condition =~ s/\$EVENT/"$event"/ig;
     $condition =~ s/\$EVTFULL/"$evtfull"/ig;
     $condition =~ s/\$EVTPART1/"$evtparts1"/ig;
     $condition =~ s/\$EVTPART2/"$evtparts2"/ig;
     $condition =~ s/\$EVTPART3/"$evtparts3"/ig;
	#}
	
	
	
	
    $condition =~ s/\$ARG/$hash->{helper}{timerarag}/g;
#$condition =~ s/\$ARG/TTT/g;
    if ( defined $evtparts3 ) {
        if ( $evtparts3 =~ '^[\d\.]+$' ) {
            $condition =~ s/\$EVTPART3/$evtparts3/ig;
        }
        else {
            $condition =~ s/\$EVTPART3/"$evtparts3"/ig;
        }
    }


	MSwitch_LOG( $name, 6,"condition3: $condition ");



## ersetze multicondition Format [NAME:READING_h0::10]

    my $x = 0;
    $condition = "START " . $condition . " END";

    while ( $condition =~
m/(.*[START|AND|OR|\&\&|\|\|\s|\(|\)]?)(\[.*::\d{1,}\])(.*?[\d|"|\]])(\s[END|AND|OR|\&\&|\|\|].*)/
      )    #z.b $WE
    {
        my $part1 = $1;
        my $part2 = $2;
        my $part3 = $3;
        my $part4 = $4;

        $x++;
        last if $x > 20;
        my $multicondition = $part2 . $part3;
        ###########
        my $middlepart = "";
        my @treffer    = $multicondition =~ m/\[(.*):(.*)(\d+)::(\d+)\](.*)/gs;

        while ( $treffer[2] <= $treffer[3] ) {
            $middlepart =
                $middlepart . " ["
              . $treffer[0] . ":"
              . $treffer[1]
              . $treffer[2] . "] "
              . $treffer[4] . " && ";
            $treffer[2]++;
        }
        chop $middlepart;
        chop $middlepart;
        chop $middlepart;
        ###########
        my $newcondition = $part1 . "(" . $middlepart . ") " . $part4;
        $condition = $newcondition;
    }

    while ( $condition =~
m/(.*[START|AND|OR|\&\&|\|\|\s|\(|\)]?)(\[.*::\d{1,}_time\])(.*?[\d|"|\]])(\s[END|AND|OR|\&\&|\|\|].*)/
      )    #z.b $WE
    {
        my $part1 = $1;
        my $part2 = $2;
        my $part3 = $3;
        my $part4 = $4;

        $x++;
        last if $x > 20;
        my $multicondition = $part2 . $part3;
        ###########
        my $middlepart = "";
        my @treffer =
          $multicondition =~ m/\[(.*):(.*)(\d+)::(\d+)(_time)\](.*)/gs;

        while ( $treffer[2] <= $treffer[3] ) {
            $middlepart =
                $middlepart . " ["
              . $treffer[0] . ":"
              . $treffer[1]
              . $treffer[2]
              . $treffer[4] . "] "
              . $treffer[5] . " && ";
            $treffer[2]++;
        }
        chop $middlepart;
        chop $middlepart;
        chop $middlepart;
        
        my $newcondition = $part1 . "(" . $middlepart . ") " . $part4;
        $condition = $newcondition;
    }

    $condition =~ s/START //ig;
    $condition =~ s/ END//ig;

#################

    $x = 0;
    my $change = $condition;



MSwitch_LOG( $name, 6,"condition: $condition ");
MSwitch_LOG( $name, 6,"change: $change ");

    # perlersetzung
    while ( $change =~ m/\{(.*?)\}/ )    #z.b $WE
    {
        my $orgstring = $1;
        my $tochange  = "\$field = " . $1;
		
		
		#MSwitch_LOG( $name, 6,"orgstring: $orgstring ");
		#MSwitch_LOG( $name, 6,"tochange: $tochange ");
        eval($tochange);
		
		#MSwitch_LOG( $name, 6,"tochange: $tochange ");
		#MSwitch_LOG( $name, 6,"field: $field ");
		
		
		if (( $field =~ m/\d\d:\d\d:\d\d?/ ) && ($orgstring =~ m/sunset||sunrise/ )){
			#MSwitch_LOG( $name, 6,"found wrong timespec ");
			chop($field);
			chop($field);
			chop($field);
			#MSwitch_LOG( $name, 6,"field: $field ");
		}
		
		
		
        # ersetze alle metazeichen
        $orgstring =~ s/(\\|\||\(|\)|\[|\]|\^|\$|\*|\+|\?|\.|\<|\>)/\\$1/ig;
        $change =~ s/\{$orgstring\}/$field/ig;
        $x++;
        last if $x > 100;
        #notausstieg
    }

MSwitch_LOG( $name, 6,"change1: $change ");




my %setmarray;







#    [ECHO_SZ:musicwecker_01]

		
		MSwitch_LOG( $name, 6,"SCHLEIFE SetMagic");
			
		$x = 0;
	    #while ( $change =~ m/(\[["a-zA-Z0-9:\.\|_-]+\])/ ) 
		#while ( $change =~ m/(\[["a-zA-Z0-9:\.\|_-]+\]:\[["a-zA-Z0-9:\.\|_-]+\])/ ) 
		 
		  while ( $change =~ m/(\[["a-zA-Z0-9:\.\|_-]+:["a-zA-Z0-9:\.\|_-]+\])/ ) 
		 
		
		 
			{
				my $treffer = $1;
				my $aktarg  = "SETMAGIC_" . $x;
				$setmarray{$aktarg} = $treffer;
				my $convertreffer = $treffer;
				$convertreffer =~ s/(\\|\||\(|\)|\[|\]|\^|\$|\*|\+|\?|\.|\<|\>)/\\$1/ig;
				MSwitch_LOG( $name, 6,"FUTaktarg: $aktarg ");
				MSwitch_LOG( $name, 6,"FUTconvertreffer: $convertreffer ");
				$change =~ s/$convertreffer/ $aktarg /ig;
				$x++;    # notausstieg notausstieg
				last if $x > 100;    # notausstieg notausstieg
			}
	#}

MSwitch_LOG( $name, 6,"change2: $change ");
#############

    my %setnewmarray;
    my %setnewminhaltarray;

    for my $key ( ( keys %setmarray ) ) {
        my $arg     = $setmarray{$key};
        my $testarg = $setmarray{$key};

        $testarg =~ s/[0-9]+//gs;


MSwitch_LOG( $name, 6,"testarg: $testarg ");



        ##########
        if ( $arg =~
'\[(ReadingsVal|ReadingsNum|ReadingsAge|AttrVal|InternalVal):(.*?):(.*?):(.*?)\]'
          )
        {
			
		MSwitch_LOG( $name, 6,"auslöser: 1 ");	
			
            my $evalstring = "$1('$2','$3','$4')";
            my $inhalt     = eval($evalstring);
            $setnewmarray{$key}       = $evalstring;
            $setnewminhaltarray{$key} = $inhalt;
            next;
        }





        ###########
        if ( $testarg =~ '\[.*?:h\]' )    #history
        {
			
			
			MSwitch_LOG( $name, 6,"auslöser: 2 ");	
			
			
            $setnewmarray{$key} = MSwitch_Checkcond_history( $arg, $name );
            if ( $setnewmarray{$key} eq "''" ) {
                $setnewmarray{$key}       = "undef";
                $setnewminhaltarray{$key} = $setnewmarray{$key};
            }
            else {
                $setnewminhaltarray{$key} = $setnewmarray{$key};
                $setnewminhaltarray{$key} = $setnewmarray{$key};
            }
            next;
        }
		
		
		
		
		

        if ( $testarg =~ '\[.*[a-zA-Z0-9_]{1}.:.*\]' )    #reading
        {
			
			
			
			MSwitch_LOG( $name, 6,"auslöser: 3 ");	
			
			
			
            $arg =~ s/"//gs;
            $arg =~ s/'//gs;
            $setnewmarray{$key} = MSwitch_Checkcond_state( $arg, $name );
            $setnewminhaltarray{$key} = eval( $setnewmarray{$key} );
            next;
        }
        $setnewmarray{$key}       = $setmarray{$key};
        $setnewminhaltarray{$key} = $setmarray{$key};
    }






    my $change1 = $change;

MSwitch_LOG( $name, 6,"changeX: $change ");


    for my $key ( ( keys %setmarray ) ) {
        my $log =
"$setmarray{$key} -> $setnewmarray{$key} -> $setnewminhaltarray{$key}";

        $data{MSwitch}{$hash}{condition}{$key} = $log;
        my $aktkey = $key;

        if ( $setnewminhaltarray{$key} =~ '^[\d\.]+$' ) {
						MSwitch_LOG( $name, 6,"auslöser: 4 ");	

            $change =~ s/ $key /$setnewminhaltarray{$key}/g;
            $change1 =~ s/ $key /$setnewminhaltarray{$key}/g;
        }
        elsif ( $setnewminhaltarray{$key} =~ '\d\d:\d\d' ) {
						MSwitch_LOG( $name, 6,"auslöser: 5 ");	

            $change =~ s/ $key /$setnewminhaltarray{$key}/g;
            $change1 =~ s/ $key /$setnewminhaltarray{$key}/g;
        }
        else {
			
			
MSwitch_LOG( $name, 6,"auslöser: 6 ");	
MSwitch_LOG( $name, 6,"auslöser: 6 -> key $key");
MSwitch_LOG( $name, 6,"auslöser: 6 ->".$setnewminhaltarray{$key}."-");

# auslöser: 6 ->[test]-


		if ( $setnewminhaltarray{$key} =~ '[test]' ) 
			{
				
				MSwitch_LOG( $name, 6,"OPTION: 1 ");
				
			$change =~ s/ $key /"$setnewminhaltarray{$key}"/g;
            $change1 =~ s/ $key /$setnewmarray{$key}/g;
			}
			else
			{
				
				MSwitch_LOG( $name, 6,"OPTION: 2 ");
				
			$change =~ s/ $key /"$setnewminhaltarray{$key}"/g;
            $change1 =~ s/ $key /$setnewmarray{$key}/g;
			}
			
			





            
        }
    }


MSwitch_LOG( $name, 6,"changeX: $change ");




    ##### timererkennung
    $x = 0;
    while ( $change =~
m/(\[!?\d{2}:\d{2}-\d{2}:\d{2}\|[!0-7]+?\]|\[!?\d{2}:\d{2}-\d{2}:\d{2}\])/
      )
    {
        my $akttimer = $1;
        my $orgtimer = $1;

        #convertreffer
        $akttimer =~ s/(\\|\||\(|\)|\[|\]|\^|\$|\*|\+|\?|\.|\<|\>)/\\$1/ig;
        my $newtimer = MSwitch_Checkcond_time( $orgtimer, $name );
        $change =~ s/$akttimer/$newtimer/g;
        $x++;    # notausstieg notausstieg
        last if $x > 20;    # notausstieg notausstieg
    }






    # zeiterkennung
    $x = 0;
    while (
        $change =~ m/(^\d\d:\d\d\s|\s\d\d:\d\d\s|\s\d\d:\d\d$|^\d\d:\d\d$)/ )
    {
        my $foundtimeorg = $1;
        my $foundtime    = $1 . ":00";
        my ( $HH, $MM, $SS ) = split( /:/, $foundtime );
        $timecondtest =~ s/\s+/ /g;
        my ( $tday, $tmonth, $tdate, $tn, $time1 ) =
          split( / /, $timecondtest );
        my $newsecond = timelocal( '00', $MM, $HH, $tdate, $tmonth, $time1 );
        $change =~ s/$foundtimeorg/ $newsecond /g;
        $x++;    # notausstieg notausstieg
        last if $x > 20;    # notausstieg notausstieg
    }






    $x = 0;
    while ( $change =~
m/(^\d\d:\d\d:\d\d\s|\s\d\d:\d\d:\d\d\s|\s\d\d:\d\d:\d\d$|^\d\d:\d\d:\d\d$)/
      )
    {

        my $foundtimeorg = $1;
        my $foundtime    = $1;
        my ( $HH, $MM, $SS ) = split( /:/, $foundtime );
        $timecondtest =~ s/\s+/ /g;
        my ( $tday, $tmonth, $tdate, $tn, $time1 ) =
          split( / /, $timecondtest );
        my $newsecond = timelocal( $SS, $MM, $HH, $tdate, $tmonth, $time1 );

        $change =~ s/$foundtimeorg/ $newsecond /g;
        $x++;    # notausstieg notausstieg
        last if $x > 20;    # notausstieg notausstieg
    }



MSwitch_LOG( $name, 6,"condition8: $condition ");
MSwitch_LOG( $name, 6,"change: $change ");

$change =~ s/@/\\@/g;
$change =~ s/$//g;


    $finalstring =
      "if (" . $change . "){\$answer = 'true';} else {\$answer = 'false';} ";
    $finalstring2 = "if (" . $change . ")";
    $finalstring1 = "if (" . $change1 . ") ";
	
	
	
	# MSwitch_LOG( $name, 6, "\n-> Bedingungsprüfung (final):\n$finalstring !");
	
	MSwitch_LOG( $name, 6,"condition9: $condition ");
	
    MSwitch_LOG( $name, 6, "\n-> Bedingungsprüfung (final):\n$finalstring !");

    my $ret;
    {
        no warnings;
        $ret = eval $finalstring;
    }

    if ($@) {
        MSwitch_LOG( $name, 1, "aufruf condcheck ############# " . __LINE__ );
        MSwitch_LOG( $name, 1, "$name EERROR: $@ " );
        MSwitch_LOG( $name, 1, "Finalstring: $finalstring" );
        MSwitch_LOG( $name, 1, "Event: $event" );
        MSwitch_LOG( $name, 1, "Eventfull: $evtfull" );
        MSwitch_LOG( $name, 1, "############# \n" );
        MSwitch_LOG( $name, 6, "############# " . __LINE__ );
        MSwitch_LOG( $name, 6, "$name EERROR: $@ " );
        MSwitch_LOG( $name, 6, "Finalstring: $finalstring" );
        MSwitch_LOG( $name, 6, "Event: $event" );
        MSwitch_LOG( $name, 6, "Eventfull: $evtfull" );
        MSwitch_LOG( $name, 6, "############# \n" );

        $hash->{helper}{conditionerror} = $@;
        return 'false';
    }

    if ( $ret ne "true" ) {
        MSwitch_LOG( $name, 6, "-> Befehlsabbruch - Bedingung nicht erfüllt " );
    }
	else{
		MSwitch_LOG( $name, 6, "-> Bedingung erfüllt " );
	}
    $hash->{helper}{conditioncheck}  = $finalstring2;
    $hash->{helper}{conditioncheck1} = $finalstring1;
    return $ret;
}

####################
sub MSwitch_Checkcond_state($$) {
    my ( $condition, $name ) = @_;
    my $hash = $modules{MSwitch}{defptr}{$name};

    my $evtfull   = $hash->{helper}{evtparts}{evtfull};
    my $event     = $hash->{helper}{evtparts}{event};
    my $evtparts1 = $hash->{helper}{evtparts}{evtpart1};
    my $evtparts2 = $hash->{helper}{evtparts}{evtpart2};
    my $evtparts3 = $hash->{helper}{evtparts}{evtpart3};

    $condition =~ s/\$EVENT/$event/ig;
    $condition =~ s/\$EVTFULL/$evtfull/ig;
    $condition =~ s/\$EVTPART1/$evtparts1/ig;
    $condition =~ s/\$EVTPART2/$evtparts2/ig;
    $condition =~ s/\$EVTPART3/$evtparts3/ig;

    my $x = 0;
    while ( $condition =~ m/(.*?)(\$SELF)(.*)?/ ) {
        my $firstpart  = $1;
        my $secondpart = $2;
        my $lastpart   = $3;
        $condition = $firstpart . $name . $lastpart;
        $x++;
        last if $x > 10;    #notausstieg
    }

    $condition =~ s/\[//;
    $condition =~ s/\]//;

    my @reading = split( /:/, $condition );
    my $return;
    my $test;

    if ( defined $reading[2] and $reading[2] eq "d" ) {
        $test = ReadingsNum( $reading[0], $reading[1], 'undef' );
        $return =
          "ReadingsNum('$reading[0]', '$reading[1]', 'undef')";    #00:00:00
    }
    else {
        $test = ReadingsVal( $reading[0], $reading[1], 'undef' );
        $return =
          "ReadingsVal('$reading[0]', '$reading[1]', 'undef')";    #00:00:00
    }
    return $return;
}
####################
sub MSwitch_Checkcond_time($$) {
    my ( $condition, $name ) = @_;
    my $conditionorg = $condition;

    $condition =~ s/!//;
    $condition =~ s/\[//;
    $condition =~ s/\]//;

    my $hash         = $defs{$name};
    my $adday        = 0;
    my $days         = '';
    my $daycondition = '';
    ( $condition, $days ) = split( /\|/, $condition )
      if index( $condition, "|", 0 ) > -1;
    my ( $tformat1, $tformat2 ) = split( /-/, $condition );
    my ( $t11,      $t12 )      = split( /:/, $tformat1 );
    my ( $t21,      $t22 )      = split( /:/, $tformat2 );
    my $hour1 = sprintf( "%02d", $t11 );
    my $min1  = sprintf( "%02d", $t12 );
    my $hour2 = sprintf( "%02d", $t21 );
    my $min2  = sprintf( "%02d", $t22 );

    if ( $hour1 eq "24" )    # test auf 24 zeitangabe
    {
        $hour1 = "00";
    }
    if ( $hour2 eq "24" ) {
        $hour2 = "00";
    }
    my $time = localtime;
    $time =~ s/\s+/ /g;
    my ( $day, $month, $date, $n, $time1 ) = split( / /, $time );
    my ( $akthour, $aktmin, $aktsec ) = split( /:/, $n );
    ############ timecondition 1
    my $timecondtest;
    my $timecond1;
    my $timecond2;
    my ( $tday, $tmonth, $tdate, $tn );
    $timecondtest = localtime;
    $timecondtest =~ s/\s+/ /g;
    ( $tday, $tmonth, $tdate, $tn, $time1 ) = split( / /, $timecondtest );
    delete $hash->{helper}{wrongtimespeccond};

    if ( $hour1 > 23 || $min1 > 59 || $hour2 > 23 || $min2 > 59 ) {
        $hash->{helper}{wrongtimespeccond} =
          "ERROR: wrong timespec in condition. $condition";
        my $return = "(0 < 0 && 0 > 0)";
        MSwitch_LOG( $name, 1,
"$name:  ERROR wrong format in Condition $condition Format must be HH:MM."
        );
        return $return;
    }
    $timecond1 = timelocal( '00', $min1, $hour1, $tdate, $tmonth, $time1 );
    $timecond2 = timelocal( '00', $min2, $hour2, $tdate, $tmonth, $time1 );
    my $timeaktuell =
      timelocal( '00', $aktmin, $akthour, $date, $month, $time1 );

    if ( $timeaktuell < $timecond2 && $timecond2 < $timecond1 ) {
        use constant SECONDS_PER_DAY => 60 * 60 * 24;
        $timecond1 = $timecond1 - SECONDS_PER_DAY;
        $adday     = 1;
    }
    if ( $timeaktuell > $timecond1 && $timecond2 < $timecond1 ) {
        use constant SECONDS_PER_DAY => 60 * 60 * 24;
        $timecond2 = $timecond2 + SECONDS_PER_DAY;
        $adday     = 1;
    }

    my $return;

    if ( $conditionorg =~ '\[!' ) {
        $condition =~ s/!//;
        $return = "($timeaktuell < $timecond1 || $timeaktuell > $timecond2)";
    }
    else {
        $return = "($timecond1 <= $timeaktuell && $timeaktuell <= $timecond2)";
    }

    if ( $days ne '' ) {
        $daycondition = MSwitch_Checkcond_day( $days, $name, $adday, $day );
        $return = "($return $daycondition)";
    }
    return $return;
}
####################
sub MSwitch_Checkcond_history($$) {
    my ( $condition, $name ) = @_;
    $condition =~ s/\[//;
    $condition =~ s/\]//;
    my $hash = $defs{$name};
    my $return;
    my $seq;
    my $x   = 0;
    my $log = $hash->{helper}{eventlog};
    if ( $hash->{helper}{history}{eventberechnung} ne
        "berechnet" )    # teste auf vorhandene berechnung
    {
        for $seq ( sort { $b <=> $a } keys %$log ) {
            my @historyevent = split( /:/, $hash->{helper}{eventlog}{$seq} );
            $hash->{helper}{history}{event}{$x}{EVENT} =
              $hash->{helper}{eventlog}{$seq};
            $hash->{helper}{history}{event}{$x}{EVTFULL} =
              $hash->{helper}{eventlog}{$seq};
            $hash->{helper}{history}{event}{$x}{EVTPART1} = $historyevent[0];
            $hash->{helper}{history}{event}{$x}{EVTPART2} = $historyevent[1];
            $hash->{helper}{history}{event}{$x}{EVTPART3} = $historyevent[2];
            $x++;
        }
        $hash->{helper}{history}{eventberechnung} = "berechnet";
    }

    my @historysplit = split( /\:/, $condition );
    my $historynumber;
    $historynumber = $historysplit[1];
    $historynumber =~ s/[a-z]+//gs;

    # den letzten inhalt ernittel ( anzahl im array )
    my $inhalt =
      $hash->{helper}{history}{event}{$historynumber}{ $historysplit[0] }; #????
    $return = "'" . $inhalt . "'";
    return $return;
}
####################
sub MSwitch_Checkcond_day($$$$) {
    my ( $days, $name, $adday, $day ) = @_;
    my $rzeichen = "==";
    my $logik    = "||";
    if ( $days =~ '^!' ) {
        $days =~ s/!//;
        $rzeichen = "!=";
        $logik    = "&&";
    }

    my %daysforcondition = (
        "Mon" => 1,
        "Tue" => 2,
        "Wed" => 3,
        "Thu" => 4,
        "Fri" => 5,
        "Sat" => 6,
        "Sun" => 7
    );
    $day = $daysforcondition{$day};
    my @daycond = split //, $days;
    my $daycond = '';
    for my $args (@daycond) {
        if ( $adday == 1 ) { $args++; }
        if ( $args == 8 ) { $args = 1 }
        $daycond .= "($day $rzeichen $args) $logik  ";
    }
    chop $daycond;
    chop $daycond;
    chop $daycond;
    chop $daycond;
    $daycond = "&& ($daycond)";
    return $daycond;
}

###################################
sub MSwitch_Clear_timer($) {
    my ( $hash, $device ) = @_;
    my $name     = $hash->{NAME};
    my $timehash = $hash->{helper}{timer};
    for my $a ( keys %$timehash ) {
        my $inhalt = $hash->{helper}{timer}{$a};
        RemoveInternalTimer($inhalt);
        $inhalt = $hash->{helper}{timer}{$a};
        $inhalt =~ s/-/ /g;
        $inhalt = $name . ' ' . $inhalt;
        RemoveInternalTimer($inhalt);
    }
    RemoveInternalTimer($hash);
    delete $hash->{helper}{timer};
}

####################
# newtimerstring
#[REPEAT=00:02*04:10-06:30|RANDOM=20:00-21:00|TIME=17:00|DAYS=1,2,3|MONTH=1,2,3,12|CW=1,2,3|ARG=12]
sub MSwitch_Createtimer($) {
    my ($hash) = @_;
    my $Name = $hash->{NAME};
    my $we           = AnalyzeCommand( 0, '{return $we}' );
    my $aktuellezeit = gettimeofday();
    my $timerexist   = 0;
	my $showevents  = AttrVal( $Name, "MSwitch_generate_Events", 0 );
    my @nexttimer;
    MSwitch_Clear_timer($hash);
    delete $hash->{helper}{wrongtimespec};
    #### aktuelle daten setzen
    my $akttimestamp = TimeNow();
    my ( $aktdate, $akttime ) = split / /, $akttimestamp;
    my ( $aktyear, $aktmonth, $aktmday ) = split /-/, $aktdate;
    my $showdate  = $aktmday . "." . $aktmonth . "." . $aktyear;
    my $showmonth = $aktmonth;
    $aktmonth -= 1;
    my $time = localtime;
    $time =~ s/\s+/ /g;
    my ( $day, $month, $date, $n, $time1 ) =
      split( / /, $time );    # day enthält aktuellen tag als wochentag
    my $aktday           = $day;
    my %daysforcondition = (
        "Mon" => 1,
        "Tue" => 2,
        "Wed" => 3,
        "Thu" => 4,
        "Fri" => 5,
        "Sat" => 6,
        "Sun" => 7
    );

    my $weekNumber = POSIX::strftime( "%V", localtime time );

    my ( $secx, $minx, $hourx, $mday, $monthx, $yearx, $wday, $ydayx, $isdstx )
      = localtime( gettimeofday() );

    $wday = 7 if $wday == 0;

    # timeranpassung an Bertriebsmode
    my $timercount = 5;
    if ( AttrVal( $Name, 'MSwitch_Mode', 'Notify' ) eq "Notify" ) 
	{
        $timercount = 2;
    }
    if ( AttrVal( $Name, 'MSwitch_Mode', 'Notify' ) eq "Toggle" ) 
	{
        $timercount = 1;
    }

    for ( my $i = 1 ; $i <= 5 ; $i++ ) {
        my $timer = ReadingsVal( $Name, '.Trigger_time_' . $i, '' );
        $timer =~ s/#\[dp\]/:/g;
        $timer =~ s/\$name/$Name/g;
        next if $timer eq "";

        $timerexist = 1;
        ## timer in felder teilen
        my @alltimers = split( /\[NEXTTIMER\]/, $timer );
		EACHTIMER: for my $einzeltimer (@alltimers) {
######################## ersetzungen
            #ersetze Snippetz
			
			$einzeltimer = MSwitch_change_snippet($hash,$einzeltimer);
			#! Achtung ggf muss die rückgabe so sein:
			# $ret =~ s/\n/#[nl]/g;

            # suche nach setmagic
            my $x = 0;
            while (
                $einzeltimer =~ m/(.*)\[([0-9]?[a-zA-Z\$]{1}.*\:.*?)\](.*)/ )
            {
                $x++;    # notausstieg
                last if $x > 20;    # notausstieg
                my $firstpart = $1;
                my $devname   = $2;
                my $lastpart  = $3;
                $devname =~ s/\$SELF/$Name/g;
                my ( $device, $reading ) = split( /:/, $devname );
                my $setmagic = ReadingsVal( $device, $reading, 'wrongformat' );
                $einzeltimer = $firstpart . $setmagic . $lastpart;
            }

            #ersetze Perl
            $x = 0;
            while ( $einzeltimer =~ m/(.*)\{(.*)\}(.*)/ ) 
			{
                $x++;    # notausstieg
                last if $x > 20;    # notausstieg
                if ( defined $2 ) 
				{
                    my $part1 = $1;
                    my $part2 = $2;
                    my $part3 = $3;
                    my $exec =
                        "my \$name='"
                      . $Name
                      . "';my \$SELF='"
                      . $Name
                      . "';my \$return = "
                      . $part2
                      . ";return \$return;";
                    $exec =~ s/#\[nl\]/\n/g;
                    {
                        no warnings;
                        $part2 = eval $exec;
                    }
					
					 if (!defined $part2 || $part2 eq "")
					 {
						 MSwitch_LOG($Name, 0, "Error bei Timer des Devices $Name \n -> einzeltimer nach perl -> $einzeltimer" );
						 
						 MSwitch_Clear_timer($hash);
						 return;
					 }
                    my $part2hh = substr( $part2, 0, 2 );
                    my $part2mm = substr( $part2, 3, 2 );
                    if ( $part2hh > 23 ) { $part2hh = $part2hh - 24 }
                    $part2       = $part2hh . ":" . $part2mm;
                    $einzeltimer = $part1 . $part2 . $part3;
                }
            }

#############
            my @timerfile = split( /\|/, $einzeltimer );
            my %timertable;
            $timertable{TIME}    = "";
            $timertable{REPEAT}  = "";
            $timertable{RANDOM}  = "";
            $timertable{WDAY}    = "";
            $timertable{YEAR}    = "";
            $timertable{CW}      = "";
            $timertable{DATE}    = "";
            $timertable{CDAY}    = "";
            $timertable{CMONTH}  = "";
            $timertable{ID}      = "";
            $timertable{WEEK}    = "";    #weekNumber
            $timertable{WEEKEND} = "";
            $timertable{MDAY}    = "";
            $timertable{ARG}     = "";

            my $id = "";
            for my $fullpart (@timerfile) {
                my ( $part1, $part2 ) = split( /=/, $fullpart );
                $timertable{$part1} = $part2 if defined $part1;
            }

            if ( $timertable{TIME} =~ m/^\d\:\d\d$/ ) {

                $timertable{TIME} = "0" . $timertable{TIME};

            }

            ## prüfe auf nur ein vorkommen einer zeitangabe TIME/RANDOM/REPEAT
            my $control = 0;
            $control++ if $timertable{TIME} ne "";
            $control++ if $timertable{REPEAT} ne "";
            $control++ if $timertable{RANDOM} ne "";
            next       if $control > 1;

######### prüfe alle bedingungen , next wenn bedingung nicht erfüllt
 # wenn bedingung nicht erfüllt next eachtimer
 # [REPEAT=00:02*04:10-06:30|RANDOM=20:00-21:00|TIME=17:00||CW=1,2,3]
 # prüfe Kalenderwoche / weekNumber ################################ weekNumber

            if ( $timertable{WEEKEND} ne "" ) {
                my $foundweekend = 0;
                if ( $we eq $timertable{WEEKEND} ) {
                    $foundweekend = 1;
                }
                next EACHTIMER if $foundweekend == 0;
            }

            if ( $timertable{WEEK} ne "" ) {
                my $even      = 0;
                my $odd       = 0;
                my $testweek  = $weekNumber / 2;
                my $testweek1 = int( $weekNumber / 2 );

                if ( $testweek == $testweek1 ) {
                    $timertable{WEEK} =~ s/even/$weekNumber/g;
                    $timertable{WEEK} =~ s/odd//g;
                }
                else {
                    $timertable{WEEK} =~ s/even//g;
                    $timertable{WEEK} =~ s/odd/$weekNumber/g;
                }

                $timertable{WEEK} =~ s/even//g;
                $timertable{WEEK} =~ s/,,/,/g;
                $timertable{WEEK} =~ s/,$//g;

                my @week = ( split( /,/, $timertable{WEEK} ) );
                my $foundweek = 0;
                for my $aktweek (@week) {
                    $foundweek++ if $aktweek == $weekNumber;
                }
                next EACHTIMER if $foundweek == 0;
            }

            # prüfe day / WDAY ################################
            if ( $timertable{WDAY} ne "" ) {
                my @weekkdays = ( split( /,/, $timertable{WDAY} ) );
                my $foundday = 0;
                for my $aktweekday (@weekkdays) {

                    $foundday++ if $wday == $aktweekday;
                }
                next EACHTIMER if $foundday == 0;
            }

            # prüfe monat / MONTH ##############################
            if ( $timertable{CMONTH} ne "" ) {
                my @month = ( split( /,/, $timertable{CMONTH} ) );
                my $foundmonth = 0;
                for my $testmonth (@month) {
                    $foundmonth++ if $testmonth == $showmonth;
                }
                next EACHTIMER if $foundmonth == 0;
            }

            # prüfe kalendertag / CDAY ################################ aktmday

            if ( $timertable{CDAY} ne "" ) {

                $aktmday =~ s/^0*(\d+)$/$1/;
                my $tomorrow = strftime( "%d", localtime time + 86400 );
                $tomorrow =~ s/^0*(\d+)$/$1/;
                if ( $tomorrow == 1 ) {
                    $timertable{CDAY} =~ s/lastday/$aktmday/g;
                }
                else {
                    $timertable{CDAY} =~ s/lastday//g;
                    $timertable{CDAY} =~ s/,,/,/g;
                    $timertable{CDAY} =~ s/,$//g;
                }

                my $even = 0;
                my $odd  = 0;

                my $testday  = $aktmday / 2;
                my $testday1 = int( $aktmday / 2 );

                if ( $testday == $testday1 ) {

                    $timertable{CDAY} =~ s/even/$aktmday/g;
                    $timertable{CDAY} =~ s/odd//g;
                }
                else {
                    $timertable{CDAY} =~ s/even//g;
                    $timertable{CDAY} =~ s/odd/$aktmday/g;

                }

                $timertable{CDAY} =~ s/even//g;
                $timertable{CDAY} =~ s/,,/,/g;
                $timertable{CDAY} =~ s/,$//g;

                my @cdays = ( split( /,/, $timertable{CDAY} ) );
                my $foundcday = 0;
                for my $aktcday (@cdays) {
                    $aktcday =~ s/^0*(\d+)$/$1/;
                    $foundcday++ if $aktmday == $aktcday;
                }

                next EACHTIMER if $foundcday == 0;
            }

            # prüfe datum / CDAY ################################ showdate
            if ( $timertable{DATE} ne "" ) {
                my @datum = ( split( /,/, $timertable{DATE} ) );
                my $founddate = 0;
                for my $aktdate (@datum) {
                    my @splitdate = ( split( /\./, $aktdate ) );
                    $splitdate[0] =~ s/\*/$aktmday/g;
                    $splitdate[1] =~ s/\*/$showmonth/g;
                    $splitdate[2] =~ s/\*/$aktyear/g;
                    $aktdate =
                      $splitdate[0] . "." . $splitdate[1] . "." . $splitdate[2];
                    $founddate++ if $aktdate eq $showdate;
                }
                next EACHTIMER if $founddate == 0;
            }

###### setze timer RANDOM
            if ( $timertable{RANDOM} ne "" ) {
                my $startrnd = substr( $timertable{RANDOM}, 0, 5 );
                my $endrnd   = substr( $timertable{RANDOM}, 6, 5 );
                my $newtimer =
                  MSwitch_Createrandom( $hash, $startrnd, $endrnd );
                $timertable{TIME} = $newtimer;
            }
###### setze timer TIMER
            if ( $timertable{TIME} ne "" ) {
                my $id = "ID" . $timertable{ID};
                $id = "" if $id eq "ID";
                my $timetoexecute = $timertable{TIME} . ":00";

                if (   substr( $timetoexecute, 0, 2 ) > 23
                    || substr( $timetoexecute, 3, 2 ) > 59 )
                {
                    $hash->{helper}{wrongtimespec} =
                      "ERROR: wrong timespec. $timetoexecute";
                    $hash->{helper}{wrongtimespec}{typ} = $i;
                    return;
                }

                my $timetoexecuteunix = timelocal(
                    substr( $timetoexecute, 6, 2 ),
                    substr( $timetoexecute, 3, 2 ),
                    substr( $timetoexecute, 0, 2 ),
                    $date,
                    $aktmonth,
                    $aktyear
                );

                my $number = $i;
                if ( $id ne "" && ( $i == 3 || $i == 4 ) ) {
                    $number += 3;
                }
                if ( $i == 5 ) { $number = 9; }
                if ( $id ne "" && $number == 9 ) { $number = 10; }

                my $sectowait = $timetoexecuteunix - $aktuellezeit;
                next EACHTIMER
                  if $sectowait <= 0;    # abbruch wenn timer abgelaufen
                my $inhalt = $timetoexecuteunix . "-" . $number . $id;

                if ( $timertable{ARG} ne "" ) {

                    $hash->{helper}{timer}{$inhalt} =
                      "$inhalt" . "-" . $timertable{ARG};
                }
                else {

                    $hash->{helper}{timer}{$inhalt} = "$inhalt";
                }

                my $msg =
                  $Name . " " . $timetoexecuteunix . " " . $number . $id;
                push @nexttimer, $timetoexecuteunix;
                InternalTimer( $timetoexecuteunix, "MSwitch_Execute_Timer",
                    $msg );
            }

            if ( $timertable{REPEAT} ne "" ) {
                my @repeats = ( split( /\*/, $timertable{REPEAT} ) );
                my $sectoadd =
                  substr( $repeats[0], 0, 2 ) * 3600 +
                  substr( $repeats[0], 3, 2 ) * 60;
                my $starttime = ( split( /-/, $repeats[1] ) )[0];
                my $endtime   = ( split( /-/, $repeats[1] ) )[1];
                my $timecondtest = localtime;
                $timecondtest =~ s/\s+/ /g;
                my ( $tday, $tmonth, $tdate, $tn, $time1 ) =
                  split( / /, $timecondtest );
                if (   substr( $starttime, 0, 2 ) > 23
                    || substr( $starttime, 3, 2 ) > 59 )
                {
                    $hash->{helper}{wrongtimespec} =
                      "ERROR: wrong timespec. $starttime";
                    return;
                }
                if (   substr( $endtime, 0, 2 ) > 23
                    || substr( $endtime, 3, 2 ) > 59 )
                {
                    $hash->{helper}{wrongtimespec} =
                      "ERROR: wrong timespec. $endtime";
                    return;
                }

                my $timecond1 = timelocal(
                    '00',
                    substr( $starttime, 3, 2 ),
                    substr( $starttime, 0, 2 ),
                    $tdate, $tmonth, $time1
                );

                my $timecond2 = timelocal(
                    '00',
                    substr( $endtime, 3, 2 ),
                    substr( $endtime, 0, 2 ),
                    $tdate, $tmonth, $time1
                );

                my $id = "ID" . $timertable{ID};
                $id = "" if $id eq "ID";

                my $number = $i;
                if ( $id ne "" && ( $i == 3 || $i == 4 ) ) {
                    $number += 3;
                }
                if ( $i == 5 ) { $number = 9; }
                if ( $id ne "" && $number == 9 ) { $number = 10; }

              EACHREPEAT: while ( $timecond1 < $timecond2 ) {
                    my $timestamp = substr( FmtDateTime($timecond1), 11, 5 );
                    if (   substr( $timestamp, 0, 2 ) > 23
                        || substr( $timestamp, 3, 2 ) > 59 )
                    {
                        $hash->{helper}{wrongtimespec} =
                          "ERROR: wrong timespec. $timestamp";
                        $hash->{helper}{wrongtimespec}{typ} = $i
                          ; # vorgesehen für zukünftige markierung fehlerhafter felder
                        return;
                    }

                    my $timetoexecute     = $timestamp . ":00";
                    my $timetoexecuteunix = timelocal(
                        substr( $timetoexecute, 6, 2 ),
                        substr( $timetoexecute, 3, 2 ),
                        substr( $timetoexecute, 0, 2 ),
                        $date,
                        $aktmonth,
                        $aktyear
                    );
                    my $sectowait = $timetoexecuteunix - $aktuellezeit;
                    $timecond1 = $timecond1 + $sectoadd;
                    next EACHREPEAT
                      if $sectowait <= 0;    # abbruch wenn timer abgelaufen
                    my $inhalt = $timetoexecuteunix . "-" . $number . $id;
                    if ( $timertable{ARG} ne "" ) {

                        $hash->{helper}{timer}{$inhalt} =
                          "$inhalt" . "-" . $timertable{ARG};
                    }
                    else {

                        $hash->{helper}{timer}{$inhalt} = "$inhalt";
                    }

                    my $msg =
                      $Name . " " . $timetoexecuteunix . " " . $number . $id;
                    push @nexttimer, $timetoexecuteunix;
                    InternalTimer( $timetoexecuteunix, "MSwitch_Execute_Timer",
                        $msg );
                }
            }
        }    # ENDE EACHTIMER
    }

    if ( $timerexist == 0 ) {

        MSwitch_CreateStatusReset( $Name, $hash, $date, $aktmonth, $aktyear );
		$showevents = MSwitch_checkselectedevent( $hash, "Next_Timer" );
        readingsSingleUpdate( $hash, "Next_Timer", "no_timer", $showevents  );
        return;
    }

    @nexttimer = sort @nexttimer;

    if ( defined $nexttimer[0] ) {
        my $nexttime = FmtDateTime( $nexttimer[0] );
        my @nt = split / /, $nexttime;
		$showevents = MSwitch_checkselectedevent( $hash, "Next_Timer" );
        readingsSingleUpdate( $hash, "Next_Timer", "no_timer_today", $showevents  ) if scalar(@nexttimer) == 0;
		$showevents = MSwitch_checkselectedevent( $hash, "Next_Timer" );
        readingsSingleUpdate( $hash, "Next_Timer", $nt[1], $showevents  ) if scalar(@nexttimer) > 0;

        my $timehash = $hash->{helper}{timer};
        my $timername = ( my @timerkeys = ( sort keys %{$timehash} ) )[0];

        my @arg = split( /-/, $hash->{helper}{timer}{$timername} );
		$showevents = MSwitch_checkselectedevent( $hash, "Next_Timer_ARG" );
        readingsSingleUpdate( $hash, "Next_Timer_ARG", $arg[2], $showevents  )
          if scalar(@nexttimer) > 0;

    }
    else {
		$showevents = MSwitch_checkselectedevent( $hash, "Next_Timer" );
        readingsSingleUpdate( $hash, "Next_Timer", "no_timer_today", $showevents  );
    }

    # berechne zeit bis 23,59 und setze timer auf create timer
    # nur ausführen wenn timer belegt
    my $newask = timelocal( '59', '59', '23', $date, $aktmonth, $aktyear );

    $newask += 2;
    my $newassktest = FmtDateTime($newask);
    my $msg         = $Name . " " . $newask . " " . 5;
    my $inhalt      = $newask . "-" . 5;
    $hash->{helper}{timer}{$newask} = "$inhalt";
    InternalTimer( $newask, "MSwitch_Execute_Timer", $msg );
    my @found_devices = devspec2array("TYPE=holiday");
    if ( @found_devices > 0 ) {
        $newask += 59;
        my $newassktest = FmtDateTime($newask);
        my $msg         = $Name . " " . $newask . " " . 51;
        my $inhalt      = $newask . "-" . 51;
        $hash->{helper}{timer}{$newask} = "$inhalt";
        InternalTimer( $newask, "MSwitch_Execute_Timer", $msg );
    }
    MSwitch_CreateStatusReset( $Name, $hash, $date, $aktmonth, $aktyear );
    return;
}

##############################

sub MSwitch_CreateStatusReset(@) {

    my ( $Name, $hash, $date, $aktmonth, $aktyear ) = @_;

    if (   AttrVal( $Name, "MSwitch_State_Counter", "off" ) eq "24_Hours"
        && AttrVal( $Name, "MSwitch_Mode", "Notify" ) ne "Notify" )
    {
        my $newask = timelocal( '59', '59', '23', $date, $aktmonth, $aktyear );
        $newask += 4;
        my $newassktest = FmtDateTime($newask);
        my $inhalt      = $newask . "-" . 52;
        $hash->{helper}{timer}{$newask} = "$inhalt";
        InternalTimer( $newask, "MSwitch_DeleteStatusReset", $hash );
    }
    return;
}
#############################
sub MSwitch_DeleteStatusReset($) {
    my ($hash) = @_;
    my $Name = $hash->{NAME};
    my $showevents = AttrVal( $Name, "MSwitch_generate_Events", 0 );
	
	$showevents = MSwitch_checkselectedevent( $hash, "off_time" );
    readingsSingleUpdate( $hash, "off_time",           0,        $showevents );
	$showevents = MSwitch_checkselectedevent( $hash, "on_time" );
    readingsSingleUpdate( $hash, "on_time",            0,        $showevents );
	$showevents = MSwitch_checkselectedevent( $hash, "last_ON_OFF_switch" );
    readingsSingleUpdate( $hash, "last_ON_OFF_switch", int time, $showevents );
    return;
}

##############################
sub MSwitch_Createrandom($$$) {
    my ( $hash, $t1, $t2 ) = @_;
    my $Name       = $hash->{NAME};
    my $testrandom = $t1 . "-" . $t2;
    my $testt1     = $t1;
    my $testt2     = $t2;
    $testt1 =~ s/\://g;
    $testt2 =~ s/\://g;

    my $timecondtest = localtime;
    $timecondtest =~ s/\s+/ /g;
    my ( $tday, $tmonth, $tdate, $tn, $time1 ) = split( / /, $timecondtest );
    my $timecond1 = timelocal(
        '00',
        substr( $t1, 3, 2 ),
        substr( $t1, 0, 2 ),
        $tdate, $tmonth, $time1
    );
    my $timecond2 = timelocal(
        '00',
        substr( $t2, 3, 2 ),
        substr( $t2, 0, 2 ),
        $tdate, $tmonth, $time1
    );
    if ( $testt2 < $testt1 ) { $timecond2 = $timecond2 + 86400 }
    my $newtime    = int( rand( $timecond2 - $timecond1 ) ) + $timecond1;
    my $timestamp  = FmtDateTime($newtime);
    my $timestamp1 = substr( $timestamp, 11, 5 );
    return $timestamp1;
}
###########################
sub MSwitch_Execute_Timer($) {
    my ($input) = @_;
    my ( $Name, $timecond, $param ) = split( / /, $input );
    my $showevents = AttrVal( $Name, "MSwitch_generate_Events", 0 );
    if ( AttrVal( $Name, 'MSwitch_Debug', '0' ) ne "0" ) { $showevents = 1 }
    my $hash = $defs{$Name};
    return "" if ( IsDisabled($Name) );

    MSwitch_LOG( $Name, 6,"\n ".localtime."\n---------- Moduleinstieg > MSwitch_Execute_Time ----------\n- timecondition: $timecond \n- parameter: $param   ");

    if ( ReadingsVal( $Name, '.V_Check', $vupdate ) ne $vupdate ) {
        my $ver = ReadingsVal( $Name, '.V_Check', '' );
        MSwitch_LOG( $Name, 1,
"$Name-> Timer blockiert, NOTIFYDEV deaktiviert - Versionskonflikt L:"
              . __LINE__ );
        $hash->{NOTIFYDEV} = 'no_trigger';
        MSwitch_Clear_timer($hash);
        return;
    }

    if ( !defined $hash || !defined $Name || $hash eq "" || $Name eq "" ) {

       MSwitch_LOG( "MSwitch_Error", 5,"##################################"  );
       MSwitch_LOG( "MSwitch_Error", 5,"MSwitch_Error in exec_timer " );
       MSwitch_LOG( "MSwitch_Error", 5,"eingehende daten: $input " );
       MSwitch_LOG( "MSwitch_Error", 5,"eingehender Hash: $hash " );
       MSwitch_LOG( "MSwitch_Error", 5,"eingehender Name: $Name ");
       MSwitch_LOG( "MSwitch_Error", 5,"Routine abgebrochen");
       MSwitch_LOG( "MSwitch_Error", 5,"##################################"  );
	 
	   MSwitch_LOG( "MSwitch_Error", 6,"##################################"  );
       MSwitch_LOG( "MSwitch_Error", 6,"MSwitch_Error in exec_timer " );
       MSwitch_LOG( "MSwitch_Error", 6,"eingehende daten: $input " );
       MSwitch_LOG( "MSwitch_Error", 6,"eingehender Hash: $hash " );
       MSwitch_LOG( "MSwitch_Error", 6,"eingehender Name: $Name ");
       MSwitch_LOG( "MSwitch_Error", 6,"Routine abgebrochen");
       MSwitch_LOG( "MSwitch_Error", 6,"##################################"  );
       return;
    }

    MSwitch_LOG( $Name, 6,"---- ausführung Timer $timecond, $param L:" . __LINE__ );

	my @arg ;

		if (!defined $hash->{helper}{timer}{ $timecond . "-" . $param })
		{
			
		#MSwitch_LOG( $Name, 0,"$Name -> evtl error in exec timer" . __LINE__ );	
		}
		else
		{
			@arg = split( /-/, $hash->{helper}{timer}{ $timecond . "-" . $param } );
		}

    MSwitch_LOG( $Name, 6,"-> ausführung Timer arg $arg[2] L:" . __LINE__ ) if (defined $arg[2]);
    $hash->{helper}{timerarag} = $arg[2];

    if ( defined $hash->{helper}{wrongtimespec}
        and $hash->{helper}{wrongtimespec} ne "" )
    {
        my $ret = $hash->{helper}{wrongtimespec};
        $ret .= " - Timer werden nicht ausgefuehrt ";
        return;
    }
    my @string = split( /ID/, $param );

    $param = $string[0];
    my $execid = 0;
    $execid = $string[1] if ( $string[1] );

    $hash->{MSwitch_Eventsave} = 'unsaved';
    if ( ReadingsVal( $Name, '.V_Check', $vupdate ) ne $vupdate ) {
        my $ver = ReadingsVal( $Name, '.V_Check', '' );
        MSwitch_LOG( $Name, 1,
                $Name
              . ' Versionskonflikt, aktion abgebrochen !  erwartet:'
              . $vupdate
              . ' vorhanden:'
              . $ver );
        return;
    }
	
	
	
	
	
#$hash->{MSwitch_IncommingHandle} = 'fromtimer' if AttrVal( $Name, 'MSwitch_Mode', 'Notify' ) ne "Dummy";
# from
readingsSingleUpdate( $hash, "last_device_trigger", "timer" , $showevents ) if AttrVal( $Name, 'MSwitch_Mode', 'Notify' ) ne "Dummy";






    if ( $param eq '5' ) {
        MSwitch_Createtimer($hash);
        return;
    }

    if ( ReadingsVal( $Name, 'timer', 'on' ) eq "off" ) {
        MSwitch_LOG( $Name, 6,
            "ausführung Timer abgebrochen ( deaktiviert ) L:" . __LINE__ );
        return;
    }







    if ( AttrVal( $Name, 'MSwitch_RandomNumber', '' ) ne '' ) {
        MSwitch_Createnumber1($hash);
    }

    my $extime = POSIX::strftime( "%H:%M", localtime );

	$showevents = MSwitch_checkselectedevent( $hash, "EVENT" );
	readingsSingleUpdate( $hash, "EVENT",$Name . ":execute_timer_P" . $param . ":" . $extime, $showevents );

	$showevents = MSwitch_checkselectedevent( $hash, "EVTFULL" );
	readingsSingleUpdate( $hash, "EVTFULL",$Name . ":execute_timer_P" . $param . ":" . $extime, $showevents );

	$showevents = MSwitch_checkselectedevent( $hash, "EVTPART1" );
	readingsSingleUpdate( $hash, "EVTPART1", $Name, $showevents );

	$showevents = MSwitch_checkselectedevent( $hash, "EVTPART2" );
	readingsSingleUpdate( $hash, "EVTPART2", "execute_timer_P" . $param, $showevents );

	$showevents = MSwitch_checkselectedevent( $hash, "EVTPART3" );
	readingsSingleUpdate( $hash, "EVTPART3", $extime, $showevents );

    $hash->{helper}{evtparts}{evtfull} =
      $Name . ":execute_timer_P" . $param . ":" . $extime;
    $hash->{helper}{evtparts}{event} =
      $Name . ":execute_timer_P" . $param . ":" . $extime;
    $hash->{helper}{evtparts}{evtpart1} = $Name;
    $hash->{helper}{evtparts}{evtpart2} = "execute_timer_P" . $param;
    $hash->{helper}{evtparts}{evtpart3} = $extime;
	
	
    if ( AttrVal( $Name, 'MSwitch_Condition_Time', "0" ) eq '1' )
	{
		my $triggercondition = MSwitch_Load_Tcond($hash);
        if ( $triggercondition ne '' ) {

            my $ret = MSwitch_checkcondition( $triggercondition, $Name,
                $hash->{helper}{evtparts}{evtfull} );
            if ( $ret eq 'false' ) {
                return;
            }
        }
    }

    # ############ timerhash anpassen , nächstes timerevent melden
    my $settime  = int(time);
    my $timehash = $hash->{helper}{timer};
    my @nexttimer;

    for my $a ( sort keys %$timehash ) {
        my @string  = split( /-/,  $hash->{helper}{timer}{$a} );
        my @string1 = split( /ID/, $string[1] );
        my $number  = $string1[0];
        my $id      = $string1[1];

        if ( $string[0] <= $settime ) {

            delete $hash->{helper}{timer}{$a};
        }
        else {
            push @nexttimer, $hash->{helper}{timer}{$a};
        }

    }
    @nexttimer = sort @nexttimer;
	my @nt;
	

	
    if ( exists $nexttimer[0] ) {
	MSwitch_LOG( $Name, 6,"-> next timer  : $nexttimer[0]\n L:" . __LINE__ );
        my @aktset   = split( /-/, $nexttimer[0] );

		if ($aktset[1] eq "5" )
		{
		$showevents = MSwitch_checkselectedevent( $hash, "Next_Timer" );
        readingsSingleUpdate( $hash, "Next_Timer", "no_timer_today", $showevents );	
		}
		else
		{
        my $nexttime = FmtDateTime( $aktset[0] );
        @nt       = split / /, $nexttime;
		$showevents = MSwitch_checkselectedevent( $hash, "Next_Timer" );
        readingsSingleUpdate( $hash, "Next_Timer", $nt[1], $showevents );
		}
    }
    else {
		$showevents = MSwitch_checkselectedevent( $hash, "Next_Timer" );
        readingsSingleUpdate( $hash, "Next_Timer", "no_timer_today", $showevents );
    }
    ##############################################################


$hash->{helper}{trigwrite}="noset";






    if ( $param eq '1' ) {
        my $cs = "set $Name on";
        MSwitch_LOG( $Name, 6,"-> finale Befehlsausführung auf Fhemebene:\n$cs\n L:" . __LINE__ );
        my $errors = AnalyzeCommandChain( undef, $cs );
        if ( defined($errors) ) {
            MSwitch_LOG( $Name, 1,
"$Name MSwitch_Execute_Timer: Fehler bei Befehlsausfuehrung ERROR $Name: $errors "
                  . __LINE__ );
        }
        #return;
    }
    if ( $param eq '2' ) {
        my $cs = "set $Name off";
        MSwitch_LOG( $Name, 6,
            "-> finale Befehlsausführung auf Fhemebene:\n$cs\n L:" . __LINE__ );




		
        my $errors = AnalyzeCommandChain( undef, $cs );
        if ( defined($errors) ) {
            MSwitch_LOG( $Name, 1,
"$Name MSwitch_Execute_Timer: Fehler bei Befehlsausfuehrung ERROR $Name: $errors "
                  . __LINE__ );
        }
        #return;
    }
	
	$showevents = MSwitch_checkselectedevent( $hash, "last_cmd" );
	#MSwitch_LOG( $Name, 6,"-> load next nt : $nt[2]\n L:" . __LINE__ );

    if ( $param eq '3' ) {
        readingsSingleUpdate( $hash, "last_cmd", "cmd_1", $showevents );
        MSwitch_Exec_Notif( $hash, 'on', 'nocheck', '', 0 );

    }
    if ( $param eq '4' ) {
        readingsSingleUpdate( $hash, "last_cmd", "cmd_2", $showevents );
        MSwitch_Exec_Notif( $hash, 'off', 'nocheck', '', 0 );
		
    }
    if ( $param eq '6' ) {
        readingsSingleUpdate( $hash, "last_cmd", "cmd_1", $showevents );
        MSwitch_Exec_Notif( $hash, 'on', 'nocheck', '', $execid );

    }
    if ( $param eq '7' ) {
        readingsSingleUpdate( $hash, "last_cmd", "cmd_2 ", $showevents );
        MSwitch_Exec_Notif( $hash, 'off', 'nocheck', '', $execid );

    }
	
    if ( $param eq '9' ) {
        MSwitch_Exec_Notif( $hash, 'on',  'nocheck', '', 0 );
        MSwitch_Exec_Notif( $hash, 'off', 'nocheck', '', 0 );
		
    }
    if ( $param eq '10' ) {
        MSwitch_Exec_Notif( $hash, 'on',  'nocheck', '', $execid );
        MSwitch_Exec_Notif( $hash, 'off', 'nocheck', '', $execid );
		
    }
	
	
	readingsSingleUpdate( $hash, "Next_Timer_ARG", "noArg", $showevents );
	$showevents = MSwitch_checkselectedevent( $hash, "Next_Timer_ARG" );
	if ( exists $nexttimer[0] ) 
	{
		
		my @aktset   = split( /-/, $nexttimer[0] );
		my $select = $aktset[0]."-".$aktset[1];

my @arg;


		if (!defined $hash->{helper}{timer}{ $select } )
		{
			
		#MSwitch_LOG( $Name, 0,"$Name -> evtl error in exec timer" . __LINE__ );	
		}
		else{
			
			@arg = split( /-/, $hash->{helper}{timer}{ $select } );
		}

			
			
			
			if (!defined $arg[2])
			{
				$arg[2] = "noArg";
			}
			
			
			if ( $arg[2] eq "")
			{
				$arg[2] = "noArg";
			}
			
			readingsSingleUpdate( $hash, "Next_Timer_ARG", $arg[2], $showevents  );
			
			
	}
	 else 
	{
        readingsSingleUpdate( $hash, "Next_Timer_ARG", "noArg", $showevents );
    }
	
	
	
    return;$hash->{helper}{trigwrite}="set";
}
####################
sub MSwitch_ChangeCode($$) {
    my ( $hash, $option ) = @_;
    my $Name = $hash->{NAME};
    my $x    = 0;               # exit secure
    while ( $option =~ m/(.*)\{(sunset|sunrise)(.*)\}(.*)/ ) {
        $x++;                   # exit secure
        last if $x > 20;        # exit secure
        if ( defined $2 ) {
            my $part2;
            {
                no warnings;
                $part2 = eval $2 . $3;
            }

            chop($part2);
            chop($part2);
            chop($part2);
            $option = $part2;
            $option = $1 . $option if ( defined $1 );
            $option .= $4 if ( defined $4 );
        }
    }
    return $option;
}
####################
sub MSwitch_Add_Device($$) {
    my ( $hash, $device ) = @_;
    my $Name = $hash->{NAME};
    my $showevents = AttrVal( $Name, "MSwitch_generate_Events", 0 );
    if ( AttrVal( $Name, 'MSwitch_Debug', '0' ) ne "0" ) { $showevents = 1 }
    my @olddevices = split( /,/, ReadingsVal( $Name, '.Device_Affected', '' ) );
    my $count = 1;
  LOOP7: for (@olddevices) {
        my ( $devicename, $devicecmd ) = split( /-AbsCmd/, $_ );
        if ( $device eq $devicename ) { $count++; }
    }
    my $newdevices .= ',' . $device . '-AbsCmd' . $count;
    my $newset = ReadingsVal( $Name, '.Device_Affected', '' ) . $newdevices;
    $newdevices = join( ',', @olddevices ) . ',' . $newdevices;
    my @sortdevices = split( /,/, $newdevices );
    @sortdevices = sort @sortdevices;
    $newdevices  = join( ',', @sortdevices );
    $newdevices  = substr( $newdevices, 1 );
    readingsSingleUpdate( $hash, ".Device_Affected", $newdevices, $showevents );
    return;
}
###################################
sub MSwitch_Del_Device($$) {
    my ( $hash, $device ) = @_;
    my $Name = $hash->{NAME};
    my @olddevices = split( /,/, ReadingsVal( $Name, '.Device_Affected', '' ) );
	my @olddevicesset = MSwitch_Load_Details($hash);
	my @newdevice;
    my @newdevicesset;
    my $count = 0;
  LOOP8: for (@olddevices) {

        if ( $device eq $_ ) {
            $count++;
            next LOOP8;
        }
        push( @newdevice,     $olddevices[$count] );
        push( @newdevicesset, $olddevicesset[$count] );
        $count++;
    }
    my ( $devicemaster, $devicedeleted ) = split( /-AbsCmd/, $device );
    $count = 1;
    my @newdevice1;
  LOOP9: for (@newdevice) {
        my ( $devicename, $devicecmd ) = split( /-AbsCmd/, $_ );
        if ( $devicemaster eq $devicename ) {
            my $newname = $devicename . '-AbsCmd' . $count;
            $count++;
            push( @newdevice1, $newname );
            next LOOP9;
        }
        push( @newdevice1, $_ );
    }
    $count = 1;
    my @newdevicesset1;
  LOOP10: for (@newdevicesset) {
        my ( $name,       @comands )   = split( /#\[NF\]/, $_ );
        my ( $devicename, $devicecmd ) = split( /-AbsCmd/, $name );
        if ( $devicemaster eq $devicename ) {
            my $newname =
                $devicename
              . '-AbsCmd'
              . $count . '#[NF]'
              . join( '#[NF]', @comands );
            push( @newdevicesset1, $newname );
            $count++;
            next LOOP10;
        }
        push( @newdevicesset1, $_ );
    }
    my $newaffected = join( ',', @newdevice1 );
    if ( $newaffected eq '' ) { $newaffected = 'no_device' }
    my $newaffecteddet = join( '#[ND]', @newdevicesset1 );
	
	delete $data{MSwitch}{$Name}{Device_Affected_Details};
	delete $data{MSwitch}{$Name}{TCond};
	MSwitch_Save_Details($hash,$newaffecteddet);
	
    readingsBeginUpdate($hash);
    readingsBulkUpdate( $hash, ".Device_Affected",         $newaffected );
    readingsEndUpdate( $hash, 0 );
	MSwitch_assoziation($hash);
    return;
}
###################################
sub MSwitch_Debug($) {
    my ($hash) = @_;
    my $Name = $hash->{NAME};
    my $debug1 = ReadingsVal( $Name, '.Device_Affected',         0 );
	my $debug2=MSwitch_Load_Details($hash);
    my $debug3 = ReadingsVal( $Name, '.Device_Events',           0 );
    $debug2 =~ s/:/ /ig;
    $debug3 =~ s/,/, /ig;
   return;
}
###################################
sub MSwitch_Delete_Delay($$) {
	
	
	
	
   my ( $hash, $device ) = @_;
    my $Name     = $hash->{NAME};
	
		MSwitch_LOG( $Name, 6, "@_" . __LINE__ );

	
	
	 
	
	
	#return;
	
	MSwitch_LOG( $Name, 6, "   ---------------------------------" . __LINE__ );
	MSwitch_LOG( $Name, 6, "-> Aufruf Delete_Delay  L:" . __LINE__ );
	MSwitch_LOG( $Name, 6, "device $device" . __LINE__ );
	
	
   # my $timehash = $hash->{helper}{delays};
	
	my $timehash = $hash->{helper}{delaydetails};
	
    if ( $device eq 'all' )
	{
		
		MSwitch_LOG( $Name, 6, "starte timehashloop ALL ...... " . __LINE__ );
        for my $a ( keys %$timehash ) 
		{
			
			my $targ = $hash->{helper}{delaydetails}{$a}{arg};
			RemoveInternalTimer($targ);
			delete $hash->{helper}{delaydetails}{$a};
			delete $hash->{helper}{delaydetails};
			
            # my $inhalt = $hash->{helper}{delays}{$a};
            # RemoveInternalTimer($a);
            # RemoveInternalTimer($inhalt);
            # delete( $hash->{helper}{delays}{$a} );
        }
    }
    else 
	{
		
		
		
		# MSwitch_LOG( $Name, 6, "starte timehashloop ...... " . __LINE__ );
        # foreach my $a ( keys %{$timehash} ) 
		# {
			# MSwitch_LOG( $Name, 6, "timehash $a" . __LINE__ );
			
            # my $pos = index( $a, "$device", 0 );
			# MSwitch_LOG( $Name, 6, "device $device" . __LINE__ );
			# MSwitch_LOG( $Name, 6, "pos $pos" . __LINE__ );
			
			
            # if ( $pos != -1 )
			# {
				
				
				 # MSwitch_LOG( $Name, 6, "remove $a" . __LINE__ );
                 # RemoveInternalTimer($a);
                 # my $inhalt = $hash->{helper}{delays}{$a};
                 # RemoveInternalTimer($a);
                 # RemoveInternalTimer($inhalt);
                 # delete( $hash->{helper}{delays}{$a} );
            # }
			
			#my $timehash = $hash->{helper}{delaydetails};
			
		#MSwitch_LOG( $Name, 6, "starte timehashloop ...... " . __LINE__ );
        for my $a ( keys %$timehash ) 
		{
			
			#MSwitch_LOG( $Name, 6, "timehash $a" . __LINE__ );
			#my $identifier=$hash->{helper}{delaydetails}{$a}{name};
			#my $tcmd = $hash->{helper}{delaydetails}{$a}{cmd};
			#my $tdevice = $hash->{helper}{delaydetails}{$a}{device};
			#my $tnumber = $hash->{helper}{delaydetails}{$a}{number};
			#my $tcheck = $hash->{helper}{delaydetails}{$a}{check};
			#my $tindikator = $hash->{helper}{delaydetails}{$a}{Indikator};
			my $tcmdzweig = $hash->{helper}{delaydetails}{$a}{cmdzweig};
			#my $tstate = $hash->{helper}{delaydetails}{$a}{state};
			my $targ = $hash->{helper}{delaydetails}{$a}{arg};
			
			
			# MSwitch_LOG( $Name, 6, "identifier $identifier" . __LINE__ );
			# MSwitch_LOG( $Name, 6, "tcmd $tcmd" . __LINE__ );
			# MSwitch_LOG( $Name, 6, "tdevice $tdevice" . __LINE__ );
			# MSwitch_LOG( $Name, 6, "tnumber $tnumber" . __LINE__ );
			# MSwitch_LOG( $Name, 6, "tcheck $tcheck" . __LINE__ );
			# MSwitch_LOG( $Name, 6, "tcmdzweig $tcmdzweig" . __LINE__ );
			# MSwitch_LOG( $Name, 6, "tstate $tstate" . __LINE__ );
			# MSwitch_LOG( $Name, 6, "identifier $identifier" . __LINE__ );
			# MSwitch_LOG( $Name, 6, "targ $targ" . __LINE__ );
			# MSwitch_LOG( $Name, 6, "----- >$device --- $tcmdzweig " . __LINE__ );
			
			
			if ($device eq $tcmdzweig)
			{
				MSwitch_LOG( $Name, 6, "----- > Delay deleted" . __LINE__ );
				RemoveInternalTimer($targ);
				delete $hash->{helper}{delaydetails}{$a};
			}
            # my $pos = index( $a, "$device", 0 );
			# MSwitch_LOG( $Name, 6, "device $device" . __LINE__ );
			# MSwitch_LOG( $Name, 6, "pos $pos" . __LINE__ );
			# my $ti = "$a-".$Name;
			# MSwitch_LOG( $Name, 6, "ti $ti" . __LINE__ );
			# MSwitch_LOG( $Name, 6, "remove $a" . __LINE__ );
            # 
        }

        for my $countdown ( keys %{ $hash->{helper}{countdown} } ) 
		{
			
			MSwitch_LOG( $Name, 6, "countdown $countdown" . __LINE__ );
            delete $hash->{helper}{countdown}{$countdown};
            my $format =AttrVal( $Name, 'MSwitch_Format_Lastdelay', "HH:MM:SS" );
            $format =~ s/HH/00/g;
            $format =~ s/MM/00/g;
            $format =~ s/SS/00/g;
            $format =~ s/ss/0/g;
			
			my $showevents = MSwitch_checkselectedevent( $hash, $countdown );
            readingsSingleUpdate( $hash, $countdown, $format, $showevents );

        }
       # delete( $hash->{helper}{delaydetails} );
    }
    return;
}

###################################
sub MSwitch_Delete_specific_Delay($$$) {
    my ( $hash, $name, $indikator ) = @_;
    my $timehash = $hash->{helper}{delays};
    my $expertmode = AttrVal( $name, 'MSwitch_Expert', "0" );
	my $showevents;
	
	
	MSwitch_LOG( $name, 6, "Aufruf MSwitch_Delete_specific_Delay ------------ $indikator  -------------" . __LINE__ );
	
    if ( $indikator =~ m/.*:.*:.*/ ) {
        my $delaydindikatorhash = $hash->{helper}{delaydetails};
        for my $a ( sort keys %$delaydindikatorhash ) {
			
			MSwitch_LOG( $name, 6, "- $a" . __LINE__ );
			
            my $checkname    = $hash->{helper}{delaydetails}{$a}{Indikator};
            my $checkcounter = $hash->{helper}{delaydetails}{$a}{name};
			
				MSwitch_LOG( $name, 6, "- checkname $checkname" . __LINE__ );
				MSwitch_LOG( $name, 6, "- checkcounter $checkcounter" . __LINE__ );
			MSwitch_LOG( $name, 6, "- indikator $indikator" . __LINE__ );
			
            if ( $checkname eq $indikator ) {
				
				
				
				MSwitch_LOG( $name, 6, "---" . __LINE__ );
				MSwitch_LOG( $name, 6, "---" . __LINE__ );
				MSwitch_LOG( $name, 6, "Foind delay to delete" . __LINE__ );
				
                my $delete = $a . "-" . $name;
				MSwitch_LOG( $name, 6, "Foind delay to delete TIMER $delete" . __LINE__ );
				MSwitch_LOG( $name, 6, "Foind delay to delete HASH $a" . __LINE__ );
                RemoveInternalTimer($delete);
                delete $hash->{helper}{delaydetails}{$a};
MSwitch_LOG( $name, 6, "---" . __LINE__ );
MSwitch_LOG( $name, 6, "---" . __LINE__ );







                if ( $expertmode eq '1' ) {
                    $hash->{helper}{countdown}{$checkcounter} = 0;
                    my $format =
                      AttrVal( $name, 'MSwitch_Format_Lastdelay', "HH:MM:SS" );
                    $format =~ s/HH/00/g;
                    $format =~ s/MM/00/g;
                    $format =~ s/SS/00/g;
                    $format =~ s/ss/0/g;
					
					$showevents = MSwitch_checkselectedevent( $hash, $checkcounter );
                    readingsSingleUpdate( $hash, $checkcounter, $format, $showevents );
                }
            }
        }
    }
    else {

        my $delaydindikatorhash = $hash->{helper}{delaydetails};
        for my $a ( sort keys %$delaydindikatorhash ) {
            my $checkname = $hash->{helper}{delaydetails}{$a}{name};
            if ( $checkname eq $indikator ) {
                my $delete = $a . "-" . $name;
                RemoveInternalTimer($delete);
                delete $hash->{helper}{delaydetails}{$a};

                if ( $expertmode eq '1' ) {
                    $hash->{helper}{countdown}{$indikator} = 0;
                    my $format =
                      AttrVal( $name, 'MSwitch_Format_Lastdelay', "HH:MM:SS" );
                    $format =~ s/HH/00/g;
                    $format =~ s/MM/00/g;
                    $format =~ s/SS/00/g;
                    $format =~ s/ss/0/g;
					
					$showevents = MSwitch_checkselectedevent( $hash, $indikator );
                    readingsSingleUpdate( $hash, $indikator, $format, $showevents );
                }
            }
        }
    }

    return;
}
##################################
# Eventsimulation
sub MSwitch_Check_Event($$) {
    my ( $hash, $eventin ) = @_;
    my $Name = $hash->{NAME};

    if ( !defined $eventin ) { $eventin = ""; }

    $eventin =~ s/~/ /g;
    my $dev_hash = "";

    if ( $eventin ne $hash ) {
        if ( ReadingsVal( $Name, '.Trigger_device', '' ) eq "all_events" ) {
            my @eventin = split( /:/, $eventin, 3 );
            if ( !defined $eventin[0] ) { $eventin[0] = ""; }
            if ( !defined $eventin[1] ) { $eventin[1] = ""; }
            if ( !defined $eventin[2] ) { $eventin[2] = ""; }

            if ( $eventin[0] eq "MSwitch_Self" ) {
                $hash->{helper}{testevent_device} = $eventin[0];
                $hash->{helper}{testevent_event} =
                  $eventin[1] . ":" . $eventin[2];
                $dev_hash = $hash;
            }
            else {
                $dev_hash = $defs{ $eventin[0] };
                $hash->{helper}{testevent_device} = $eventin[0];
                $hash->{helper}{testevent_event} =
                  $eventin[1] . ":" . $eventin[2];
            }
        }
        else {
            my @eventin = split( /:/, $eventin, 3 );

            if ( !defined $eventin[0] ) { $eventin[0] = ""; }
            if ( !defined $eventin[1] ) { $eventin[1] = ""; }
            if ( !defined $eventin[2] ) { $eventin[2] = ""; }

            if ( $eventin[0] ne "MSwitch_Self" ) {
                $dev_hash =
                  $defs{ ReadingsVal( $Name, '.Trigger_device', '' ) };
                $hash->{helper}{testevent_device} =
                  ReadingsVal( $Name, '.Trigger_device', '' );
                $hash->{helper}{testevent_event} =
                  $eventin[0] . ":" . $eventin[1];
            }
            else {
                $dev_hash = $hash;
                $hash->{helper}{testevent_device} = "MSwitch_Self";
                $hash->{helper}{testevent_event} =
                  $eventin[1] . ":" . $eventin[2];
            }
        }
    }

    if ( $eventin eq $hash ) {
        my $logout = $hash->{helper}{writelog};
        my $triggerdevice =
          ReadingsVal( $Name, '.Trigger_device', 'no_trigger' );
        if ( ReadingsVal( $Name, '.Trigger_device', '' ) eq "all_events" ) {
            $dev_hash                         = $hash;
            $hash->{helper}{testevent_device} = 'Logfile';
            $hash->{helper}{testevent_event}  = "writelog:" . $logout;
        }
        elsif ( ReadingsVal( $Name, '.Trigger_device', '' ) eq "Logfile" ) {
            $dev_hash                         = $hash;
            $hash->{helper}{testevent_device} = 'Logfile';
            $hash->{helper}{testevent_event}  = "writelog:" . $logout;
        }
        else {
            $dev_hash = $defs{ ReadingsVal( $Name, '.Trigger_device', '' ) };
            $hash->{helper}{testevent_device} =
              ReadingsVal( $Name, '.Trigger_device', '' );
            $hash->{helper}{testevent_event} = "writelog:" . $logout;
        }
    }

    MSwitch_Notify( $hash, $dev_hash );
    delete $hash->{helper}{testevent_device};
    delete $hash->{helper}{testevent_event};
    return;
}

#########################################
sub MSwitch_makeAffected($) {
    my ($hash)  = @_;
    my $Name    = $hash->{NAME};
    my $devices = '';
    my %saveaffected;
    my @affname;
    my $affected = ReadingsVal( $Name, '.Device_Affected', 'nodevices' );
    my @affected = split( /,/, $affected );
  LOOP30: for (@affected) {
        @affname = split( /-/, $_ );
        $saveaffected{ $affname[0] } = 'on';
    }
    for my $a ( keys %saveaffected ) {
        $devices .= $a . ' ';
    }
    chop($devices);
    return $devices;
}

#############################
sub MSwitch_checktrigger_new(@) {
    my ( $own_hash, $triggerfield, $zweig ) = @_;

    my $device       = $own_hash->{helper}{evtparts}{device};
    my $eventstellen = $own_hash->{helper}{evtparts}{parts};
    my $ownName      = $own_hash->{NAME};
    my $eventcopy    = $own_hash->{helper}{evtparts}{evtfull};

    return if !defined $eventcopy;

	MSwitch_LOG( $ownName, 6, "-> ---> checktrigger $triggerfield, $zweig  L:" . __LINE__ );

	if ( $triggerfield =~ m/\[(.*)\:(.*)\]/ ) {
		
		MSwitch_LOG( $ownName, 6, "-> teste auf SM $triggerfield, $zweig  L:" . __LINE__ );
		
		
        $triggerfield = MSwitch_check_setmagic_i( $own_hash, $triggerfield );
		
		MSwitch_LOG( $ownName, 6, "-> nach SM $triggerfield, $zweig  L:" . __LINE__ );
    }

    my @eventsplit =
      split( /:/, $eventcopy, $own_hash->{helper}{evtparts}{parts} );
    my @triggerarray = split( /:/, $triggerfield );
    if ( @triggerarray == 1 && $triggerarray[0] =~ m/^[A-Z]+$/ ) {
        unshift( @triggerarray, "global" );
        push( @triggerarray, 'undef' );

        $triggerfield = join ":", @triggerarray;

    }

    if ( @triggerarray == 2 ) {

        # Systemumstellung Trigger 2stellig auf trigger 3stellig
        unshift( @triggerarray, $own_hash->{helper}{evtparts}{device} );
        $triggerfield = join ":", @triggerarray;
    }

    my $triggeron     = ReadingsVal( $ownName, '.Trigger_on',      '' );
    my $triggeroff    = ReadingsVal( $ownName, '.Trigger_off',     '' );
    my $triggercmdon  = ReadingsVal( $ownName, '.Trigger_cmd_on',  '' );
    my $triggercmdoff = ReadingsVal( $ownName, '.Trigger_cmd_off', '' );
    my $sequenzstate = ReadingsVal( $ownName, "SEQUENCE", '' );
    my $answer = "";

    # trigger ist sequenzmatch
    if ( $triggerfield eq "match_sequenz" ) {
        if ( $sequenzstate eq "match" ) {
            return $zweig;
        }
    }

########## teste zusatzbedingung #################
    # trigger enthält bedingung
    if ( $triggerfield =~ m/(.*)\[(.*)(\[.*?\])/ ) {
        my $begin     = $1;
        my $start     = $2;
        my $setmagic  = $3;
        my $workmagic = $3;
        $workmagic =~ s/\$SELF/$ownName/;
        $workmagic =~ s/.$//;
        $workmagic =~ s/^.//;
        my ( $device, $reading ) = split( /:/, $workmagic );
        my $magicinhalt = ReadingsVal( $device, $reading, 0 );
        $triggerfield = $begin . "[" . $start . $magicinhalt . "]";
    }

    if ( $triggerfield =~ m/(.*)\[(.*)\]/ ) {

        my $eventpart      = $1;
        my $eventbedingung = $2;
        $triggerfield = $eventpart;

        @triggerarray = split( /:/, $triggerfield );

        my $position;
        for ( my $i = 0 ; $i < 3 ; $i++ ) {

            if ( $triggerfield =~ m/^.*$/ ) {
                $position = $i;
            }
        }
        my $staris = $eventsplit[$position];
        my $newcondition = $eventbedingung;

        if ( $staris =~ m/^-?\d+(?:[\.,]\d+)?$/ ) {
            $newcondition =~ s/\*/$staris/g;
        }
        else {
            $newcondition =~ s/\*/"$staris"/g;

            # teste auf string/zahl vergleich
            my $testccondition = $newcondition;
            $testccondition =~ s/ //g;
            if ( $testccondition =~ m/(".*"(>|<)\d+)/ ) {
                return 'undef';
            }
        }

        my $ret = MSwitch_checkcondition( $newcondition, $ownName, $eventcopy );
		
		if ($ret ne "true"){
		MSwitch_LOG( $ownName, 6, "-> checktrigger answer = nicht wahr  L:" . __LINE__ );	
		MSwitch_LOG( $ownName, 6, "-> event: $eventcopy - condition: $newcondition  L:" . __LINE__ );	
        return 'undef' ;
		
		}
	
        $answer = "wahr";
    }

    # trigger enthält perl
    if ( $triggerfield =~ m/(.*?)\{(.*)\}/ ) {
        my $SELF = $ownName;
        my $exec = "\$triggerfield = " . $2;
        {
            no warnings;
            eval($exec);
        }
        $triggerfield = $1 . $triggerfield . $3;
    }

    if ( $triggerfield eq "*" ) {
        $triggerfield = ".*:.*:.*";
    }

################

    if ( $eventcopy =~ m/^$triggerfield/ ) 
	{
        $answer = "wahr";
		MSwitch_LOG( $ownName, 6, "-> checktrigger answer = wahr  L:" . __LINE__ );	
		MSwitch_LOG( $ownName, 6, "-> event: $eventcopy - triggerfeld: $triggerfield  L:" . __LINE__ );			
    }

    if (   $zweig eq 'on'
        && $answer eq 'wahr'
        && $eventcopy ne $triggercmdoff
        && $eventcopy ne $triggercmdon
        && $eventcopy ne $triggeroff )
    {
        return 'on';
    }

    if (   $zweig eq 'off'
        && $answer eq 'wahr'
        && $eventcopy ne $triggercmdoff
        && $eventcopy ne $triggercmdon
        && $eventcopy ne $triggeron )
    {
        return 'off';
    }

    if ( $zweig eq 'offonly' && $answer eq 'wahr' ) {
        return 'offonly';
    }

    if ( $zweig eq 'ononly' && $answer eq 'wahr' ) {
        return 'ononly';
    }
    return 'undef';
}
###############################
sub MSwitch_VersionUpdate($) {
    my ($hash)  = @_;
    my $Name    = $hash->{NAME};
    if ( $Name eq "MSwitch_Config" && ReadingsVal($Name, ".msconfig", 0) eq "1" ) {
        InternalTimer(gettimeofday() + 1, "MSwitch_RefreshConfig", "structure", 0);
        return;
    }
    my $message = "";
    $message .= "MSwitch-Strukturupdate -> Autoupdate fuer MSwitch_Device $Name  \n";
	my $test = ReadingsVal( $Name, '.Device_Affected_Details', 'no_device' );

	if ($test ne "no_device"){
	$message.="     -> Anpassung der .Device_Affected_Details_new fuer $Name \n";
		
	$test =~ s/#\[dp\]/:/g;
	$test =~ s/#\[pt\]/./g;
    $test =~ s/#\[ti\]/~/g;
    $test =~ s/#\[se\]/;/g;
    $test =~ s/#\[dp\]/:/g;
    $test =~ s/\(DAYS\)/|/g;
    $test =~ s/#\[ko\]/,/g;     #neu
    $test =~ s/#\[bs\]/\\/g;    #neu
		
	delete $data{MSwitch}{$Name}{Device_Affected_Details};
	delete $data{MSwitch}{$Name}{TCond};
	#MSwitch_LOG( "test", 0,"ALL MSHEX ".__LINE__ );
	readingsSingleUpdate( $hash, ".Device_Affected_Details_new", MSwitch_Hex($test), 1 );	
	fhem("deletereading $Name .Device_Affected_Details");
	}

	my $test1 = ReadingsVal( $Name, '.sysconf', 'no_device' );

	if ($test1 ne "no_device"){
	$message.="     -> Anpassung der .sysconf fuer $Name \n";
	    $test1 =~ s/#\[tr\]/[tr]/g;
        $test1 =~ s/#\[wa\]/|/g;
        $test1 =~ s/#\[sp\]/ /g;
        $test1 =~ s/#\[se\]/;/g;
        $test1 =~ s/#\[bs\]/\\/g;
        $test1 =~ s/#\[dp\]/:/g;
        $test1 =~ s/#\[st\]/'/g;
        $test1 =~ s/#\[dst\]/\"/g;
        $test1 =~ s/#\[tab\]/    /g;
        $test1 =~ s/#\[ko\]/,/g;
        $test1 =~ s/\[tr\]/#[tr]/g;
#MSwitch_LOG( "test", 0,"ALL MSHEX ".__LINE__ );
	readingsSingleUpdate( $hash, ".sysconf", MSwitch_Hex($test1), 1 );
	fhem("deletereading $Name .Device_Affected_Details");
}

#########################################

	my $test2 = ReadingsVal( $Name, '.Trigger_condition', '' );
	if ($test2 ne "no_device"){
	$message.="     -> Anpassung der .Trigger_condition fuer $Name \n";
	$test2 =~ s/#\[sp\]/ /g;				
	$test2 =~ s/#\[dp\]/:/g; 
    $test2 =~ s/#\[pt\]/./g;
    $test2 =~ s/#\[ti\]/~/g;
	$test2 =~ s/#\[pt\]/./g;	
	#MSwitch_LOG( "test", 0,"ALL MSHEX ".__LINE__ );
	readingsSingleUpdate( $hash, ".Trigger_condition", MSwitch_Hex($test2), 1 ); 
	
	}
	$message.="     -> Loesche DEF fuer $Name \n";
	delete $hash->{DEF};

	$message.="     -> Anpassung der .V_Check fuer $Name \n";
	readingsSingleUpdate( $hash, ".V_Check", $vupdate, 0 );
		
	$message.="     -> Neuinitialisierung fuer $Name \n";
	MSwitch_LoadHelper($hash);
		
	$message.="     -> Loesche .Device_Events fuer $Name \n";
	readingsSingleUpdate( $hash, ".Device_Events", "no_trigger", 0 );
	 
	
	# Existing Config device is refreshed from the update template, never deleted.
    return;
}

########################################
sub MSwitch_restore_this($$) {

    # arg backupfile oder configfile
    my ( $hash, $arg ) = @_;
    my $Name    = $hash->{NAME};
    my $Zeilen  = "";
    my $aktname = $hash->{NAME};
   
	my $pfad =  AttrVal( 'global', 'backupdir', $restoredirn ) ;
	$pfad.="/MSwitch/";
	my $ret = "MSwitch $Name restored.\nPlease refresh device.";
	$Zeilen = $data{MSwitch}{$Name}{backupdatei};

 if ( $arg eq "configdevice" ) 
 {
	$aktname = "MSwitch_Config";
    my $error1 = AnalyzeCommand( $hash, "define " . $aktname . " mswitch" );
    if ( defined($error1) ) {
                my $encoded = urlEncode($error1);
                FW_directNotify( "FILTER=$Name", "#FHEMWEB:WEB",
                    "information('!!! Fehler aufgetreten: $encoded')", "" );
                
        }

	 
	if ( open( HELP, "<./$conffile" ) ) 
	{
    while (<HELP>) {
        $Zeilen .= $_;
    }
    close(HELP);
	}
	$ret = "MSwitch_Configdefice $Name wurde installiert.";
	}


    if ( $arg eq "configfile" ) {
        $Zeilen = $data{MSwitch}{$Name}{backupdatei};
        $data{MSwitch}{$Name}{backupdatei} = "";
    }



    if ( $arg eq "backupfile" ) {
        open( BACKUPDATEI,
            "<" . $pfad . "MSwitch_Device_" . $Name . ".txt" )
          || return "no Backupfile found!";
        while (<BACKUPDATEI>) {
            $Zeilen .= $_;
        }
        close(BACKUPDATEI);
    }
	

	
	if ( $arg eq "undo" ) {

	    $Zeilen = $data{MSwitch}{$hash}{undo};
		delete $data{MSwitch}{$hash}{undotime};
		delete $data{MSwitch}{$hash}{undo};
	
	}
	
	
	$Zeilen=MSwitch_Asc($Zeilen);
    my $backupdatei = $Zeilen;
    my @found = split( /\n/, $backupdatei );

    for (@found) {
        if ( $_ =~ m/#A (.*) -> (.*)/ )    # setattr
        {
            my $inhalt  = $2;
            my $aktattr = $1;
            next if MSwitch_UI_RetiredAttr($aktattr);
            $inhalt =~ s/#\[nl\]/\n/g;
            $inhalt =~ s/;/;;/g;
            my $cs = "attr $aktname $aktattr $inhalt";
            my $errors = AnalyzeCommandChain( undef, $cs );
            if ( defined($errors) ) {
                $data{MSwitch}{runningbackuperror} .= "\n - $errors";
            }
        }



if ( $_ =~ m/#UUID -> (.*)/ )    # setreading
        {
            my $aktattr = $1;
			#MSwitch_LOG( "test", 0,"setze uuid n:$aktattr / I:".__LINE__ );
			$defs{$aktname}{FUUID} = $aktattr;  
		}
			

        if ( $_ =~ m/#S (.*?) -> (.*)/ )    # setreading
        {
            next if $1 eq "last_exec_cmd";
            next if $1 eq "EVTPART1";
            next if $1 eq "EVTPART2";
            next if $1 eq "EVTPART3";
            next if $1 eq "EVENT";
            next if $1 eq "last_activation_by";
            next if $1 eq "waiting";
            next if $1 eq "Next_Timer";
            next if $1 eq "last_event";

            if ( $2 eq 'undef' || $2 eq '' || $2 eq ' ' ) 
			{
            }
            else {
                my $Zeilen1 = $2;
                my $reading = $1;
                $Zeilen1 =~ s/#\[nl\]/\n/g;
				
				if ($reading eq ".Device_Affected_Details_new" || $reading eq ".sysconf" || $reading eq ".Trigger_condition")
				{
					#MSwitch_LOG( "test", 0,"ALL MSHEX ".__LINE__ );
					$Zeilen1=MSwitch_Hex($Zeilen1);
				}

                my $cs = "setreading $aktname $reading $Zeilen1";
                my $errors = AnalyzeCommandChain( undef, $cs );
                if ( defined($errors) ) {
                    $data{MSwitch}{runningbackuperror} .=
                      "\n - $aktname: $errors";
                    $data{MSwitch}{runningbackuperror} .=
                      "\n verursachende Zeile:";
                    $data{MSwitch}{runningbackuperror} .= "\n   $errors";
                }
            }
        }
    }

	delete $data{MSwitch}{$Name}{Device_Affected_Details};
	delete $data{MSwitch}{$Name}{TCond};

    MSwitch_UI_RemoveRetiredAttrs($aktname);

    if ( $arg eq "configfile" ) {
        return;
    }

	if ( $arg eq "configdevice" ) {
        return;
    }
	
    MSwitch_LoadHelper($hash);
	MSwitch_Createtimer($hash);
    return $ret;
}

################################
sub MSwitch_backup_this($$) {
    my ( $hash, $arg ) = @_;
    my $Name  = $hash->{NAME};
    my $modus = "backup";

    if ( $arg eq "cleanup" ) {
        $modus = "cleanup";
    }
	
	
	 if ( $arg eq "support" ) {
        $modus = "support";
    }
	

    if ( $arg eq "rename" ) {
        $modus = "rename";
    }

    if ( $arg eq "getconfig" ) {
        $modus = "config";
    }

    if ( $arg eq "undo" ) {
        $modus = "undo";
    }

    if ( $arg eq "getraw" ) {
        $modus = "getraw";
    }

    my %keys;
    my $INFO = "";
    my $BD   = "#T -> Einzelrestore\n";
    $BD .= "#N -> $Name\n";
	
	my $uuid = $defs{$Name}{FUUID};
	$BD .= "#UUID -> $uuid\n";








    my $testreading = $hash->{READINGS};
    my @areadings   = keys %$testreading;

    for my $key (@areadings) {
        next if $key eq "last_exec_cmd";
        next if $key eq "EVENT";
        next if $key eq "EVTFULL";
        next if $key eq "EVTPART1";
        next if $key eq "EVTPART2";
        next if $key eq "EVTPART3";
        next if $key eq "Next_Timer";
        next if $key eq "last_ID";
		
        my $tmp = ReadingsVal( $Name, $key, 'undef' );
		
		if (
				$key eq ".Device_Affected_Details_new" ||
				$key eq ".sysconf"||
				$key eq ".Trigger_condition"
				)
				{
					$tmp=MSwitch_Asc($tmp);	
				}
		
        $tmp =~ s/\n/#[nl]/g;
        $BD .= "#S $key -> $tmp\n";
    }

    if ( $modus ne "undo" and $modus ne "getraw" and $modus ne "cleanup"  and $modus ne "support" 
)
	{
        for my $attrdevice ( keys %{ $attr{$Name} } ) 
		{
            next if MSwitch_UI_RetiredAttr($attrdevice);
            my $attr = AttrVal( $Name, $attrdevice, '' );
            my $inhalt = "#A $attrdevice -> " . $attr;
            $inhalt =~ s/\n/#[nl]/g;
            $BD .= $inhalt . "\n";
        }
#MSwitch_LOG( "test", 0,"ALL MSHEX ".__LINE__ );
		$BD = MSwitch_Hex($BD);	
    }
	
	
	
	
	    if ( $modus eq "support" 
)
	{
        for my $attrdevice ( keys %{ $attr{$Name} } ) 
		{
            next if MSwitch_UI_RetiredAttr($attrdevice);
            my $attr = AttrVal( $Name, $attrdevice, '' );
            my $inhalt = "#A $attrdevice -> " . $attr;
            $inhalt =~ s/\n/#[nl]/g;
            $BD .= $inhalt . "\n";
        }
#MSwitch_LOG( "test", 0,"ALL MSHEX ".__LINE__ );
		#$BD = MSwitch_Hex($BD);	
    }
	
	
	
	
	

    if ( $modus eq "rename" ) 
	{
        return $BD;
    }

#############
    # modus getconfig
    if ( $modus eq "config" ) {
			asyncOutput( $hash->{CL},
			"<html><center>Configfile kann über den Wizard eingespielt werden.<br>"
			."<input type=\"button\" value=\"Copy to Clipboard\" "
			."style=\"text-align: center; background-color: Transparent;  font-size: 0.6em; height: 18px; width: #150px;\" "
			."onclick=\" javascript:"
			."var t = document.getElementById(\\\'edit1\\\');"
			."t.select();"
			."document.execCommand(\\\'copy\\\');"
			."\">"
			."<textarea name=\"edit1\" id=\"edit1\" rows=\""
          . "400\" cols=\"220\" STYLE=\"font-family:Arial;font-size:9pt;\">"
          . $BD
          . "</textarea><br></html>" );
    return;
    }

    if ( $modus eq "undo" ) 
	{
        return $BD;
    }

    if ( $modus eq "cleanup"||$modus eq "support"  ) 
	{
        ($BD) =~ s/(.|\n)/sprintf("%02lx ", ord $1)/eg;
        $BD =~ s/ //g;
        return $BD;
    }

    if ( $modus eq "getraw" )
	{
        ($BD) =~ s/(.|\n)/sprintf("%02lx ", ord $1)/eg;
        $BD =~ s/ //g;
        $BD .= "\n";
        for my $attrdevice ( keys %{ $attr{$Name} } ) {
            next if MSwitch_UI_RetiredAttr($attrdevice);
            my $attr = AttrVal( $Name, $attrdevice, '' );
            my $inhalt = "attr $Name $attrdevice " . $attr;
            $inhalt =~ s/\n/\\\n/g;
            $BD .= $inhalt . "\n";
        }
        return $BD;
    }
#############
# modus backup
my $nzusatz="MSwitch_Device_";
my $pfad =  AttrVal( 'global', 'backupdir', $restoredirn ) ;
$pfad.="/MSwitch/";


if(-d $pfad) {
	# nichtvorhanden 
	} else { mkdir($pfad ,0777);}
#    open( BACKUPDATEI, ">" . $pfad . "MSwitch_Device_" . $Name . ".txt" );
open( BACKUPDATEI, ">" . $pfad . $nzusatz . $Name . ".txt" );

    print BACKUPDATEI "$BD";
    close(BACKUPDATEI);
    return "ready";
}

##########################

# lieferrt verfügbare backups an configdevice
sub MSwitch_Get_Backup($) {
    my ($hash) = @_;
    my $Name = $hash->{NAME};
	
	my $pfad =  AttrVal( 'global', 'backupdir', $restoredirn ) ;
	$pfad.="/MSwitch/";
	
    opendir( DIR, "$pfad" ) || MSwitch_fileerror($hash);
    my @files = grep { /MSwitch_Full_.*/ } readdir DIR;
    closedir(DIR);

    opendir( DIR, "$pfad" ) || MSwitch_fileerror($hash);
    my @files1 = grep { /MSwitch_Save.*/ } readdir DIR;
    closedir(DIR);

    opendir( DIR, "$pfad" ) || MSwitch_fileerror($hash);
    my @files2 = grep { /MSwitch_Device_.*/ } readdir DIR;
    closedir(DIR);
	
    if ( @files == 0 && @files1 == 0 && @files2 == 0 ) { return "leer"; }

    return "@files @files1 DEVICES @files2";
}
####################################################
sub MSwitch_fileerror($) {
    my ($hash) = @_;
    my $Name = $hash->{NAME};
    MSwitch_LOG( $Name, 5, "no Restoredir $restoredir found!" );
    return;
}

################################
sub MSwitch_FullBackup_save(@) {
    my ($hash) = @_;
    my $Name = $hash->{NAME};
    MSwitch_LOG( $Name, 1, "$Name delayed Shutdown: start MSwitch_Save" );
    MSwitch_FullBackup( $hash, "save" );
    CancelDelayedShutdown($Name);
    return;
}

################################
sub MSwitch_FullBackup(@) {
    my ( $hash, $arg ) = @_;
    my $Name = $hash->{NAME};
    my %keys;
    my $BD   = "";
    my $INFO = "";
    my $time = localtime;
    $time =~ s/\s+/ /g;
    my @time = split( / /, $time );
    my $newtime;    # = $time[2].".".$time[1].".".$time[4]."_".$time[3];
    if ( !defined $arg ) { $arg = ""; }
    my $ans = @time;
    if ( $ans == 6 ) {
        $newtime = $time[3] . "" . $time[1] . "" . $time[5] . "_" . $time[4];
    }

    else {
        $newtime = $time[2] . "" . $time[1] . "" . $time[4] . "_" . $time[3];
    }

    my %MONATE = (
	'Jan' => '01',
	'Feb' => '02',
	'Mar' => '03',
	'Apr' => '04',
	'May' => '05',
	'Jun' => '06',
	'Jul' => '07',
	'Aug' => '08',
	'Sep' => '09',
    'Oct' => '10',	
	'Nov' => '11',
	'Dec' => '12'
    );
    my $MONKEYS = join( "|", keys(%MONATE) );
    if ( $arg ne "save" ) {
        FW_directNotify( "FILTER=$Name", "#FHEMWEB:WEB",
            "information('- $newtime')", "" );
    }
    $newtime =~ s/($MONKEYS)/$MONATE{$1}/g;
	$newtime =~ s/://g;
    $BD .= "#T -> Fullrestore\n";
    # For backup-and-delete, enumerate all defined MSwitch devices, not just defptr.
    my @devices = $arg eq "delete" ? devspec2array("TYPE=MSwitch") : keys %{ $modules{MSwitch}{defptr} };
    my @delete_after_backup;
    for my $testdevice ( @devices )
    {
        if ( ReadingsVal( $testdevice, '.msconfig', 'undef' ) eq "1" ) {
            next;
        }

        if ( $arg ne "save" ) {
            FW_directNotify( "FILTER=$Name", "#FHEMWEB:WEB",
                "information('- schreibe Daten für $testdevice')", "" );
        }

        my $devhash     = $defs{$testdevice};
        my $testreading = $devhash->{READINGS};
        my @areadings   = keys %$testreading;

        $BD .= "#N -> $testdevice\n";

my $uuid = $defs{$testdevice}{FUUID};
	$BD .= "#UUID -> $uuid\n";


        for my $key (@areadings) {
            next if $key eq "last_exec_cmd";
            next if $key eq "EVENT";
            next if $key eq "EVTFULL";
            next if $key eq "EVTPART1";
            next if $key eq "EVTPART2";
            next if $key eq "EVTPART3";
            next if $key eq "Next_Timer";
            next if $key eq "last_ID";

            my $tmp = ReadingsVal( $testdevice, $key, 'undef' );
           

			if (
				$key eq ".Device_Affected_Details_new" ||
				$key eq ".sysconf"||
				$key eq ".Trigger_condition"
				)
				{
					$tmp=MSwitch_Asc($tmp);	
				}

			$tmp =~ s/\n/#[nl]/g;
            $BD .= "#S $key -> $tmp\n";
        }

        for my $attrdevice ( keys %{ $attr{$testdevice} } ) {
            next if MSwitch_UI_RetiredAttr($attrdevice);
            my $attr = AttrVal( $testdevice, $attrdevice, '' );
            my $inhalt = "#A $attrdevice -> " . $attr;
            $inhalt =~ s/\n/#[nl]/g;
            $BD .= $inhalt . "\n";
        }

        push @delete_after_backup, $testdevice if $arg eq "delete";
    }
#MSwitch_LOG( "test", 0,"ALL MSHEX ".__LINE__ );
$BD = MSwitch_Hex($BD);

my $pfad =  AttrVal( 'global', 'backupdir', $restoredirn ) ;
$pfad.="/MSwitch/";

if(-d $pfad) {  
               # nichtvorhanden  
        }
        else {  
             mkdir($pfad ,0777);
        }


    if ( $arg eq "save" ) {
        open( BACKUPDATEI, ">" . $pfad . "MSwitch_Save.txt" );
		print BACKUPDATEI "$BD";
        close(BACKUPDATEI);
      
	  
	  
	  
        return;
    }
    else {
        my $backup_path = $pfad . "MSwitch_Full_" . $newtime . ".txt";
        my $written = 0;
        if ( open(my $backup_fh, ">", $backup_path) ) {
            my $printed = print {$backup_fh} $BD;
            my $closed = close($backup_fh);
            $written = $printed && $closed && (-s $backup_path == length($BD));
        }
        if (!$written) {
            FW_directNotify("FILTER=$Name", "#FHEMWEB:WEB",
                "information('Backup fehlgeschlagen. Keine Devices geloescht.')", "");
            return "MSwitch-Backup fehlgeschlagen: $backup_path";
        }

        # Only delete devices included in the successfully written backup.
        # Check the hidden Config marker again immediately before deletion.
        for my $testdevice (@delete_after_backup) {
            next unless exists $defs{$testdevice} && ($defs{$testdevice}{TYPE} // '') eq 'MSwitch';
            next if ReadingsVal($testdevice, '.msconfig', '0') eq '1';
            my $error = AnalyzeCommand($hash, "delete " . $testdevice);
            if (defined($error) && length($error)) {
                my $encoded = urlEncode($error);
                FW_directNotify("FILTER=$Name", "#FHEMWEB:WEB",
                    "information('Loeschen fehlgeschlagen: $encoded')", "");
            } else {
                FW_directNotify("FILTER=$Name", "#FHEMWEB:WEB",
                    "information('- delete $testdevice')", "");
            }
        }

        FW_directNotify( "FILTER=$Name", "#FHEMWEB:WEB", "information(' ')",
            "" );
        FW_directNotify(
            "FILTER=$Name",
            "#FHEMWEB:WEB",
"information('############################################################################')",
            ""
        );
        FW_directNotify(
            "FILTER=$Name",
            "#FHEMWEB:WEB",
            "information('Backupdatei "
              . $pfad
              . "MSwitch_Full_$newtime wurde geschrieben.')",
            ""
        );
        FW_directNotify(
            "FILTER=$Name",
            "#FHEMWEB:WEB",
"information('############################################################################')",
            ""
        );
        return "MSwitch_" . $newtime . ".txt";
    }
}

################################

# lieferrt backupinhalt an browser
sub MSwitch_Get_Backup_inhalt(@) {

    my ( $hash, $arg1 ) = @_;
    my $Name   = $hash->{NAME};
    my $string = $arg1;
    my $Zeilen = "";
	
	my $pfad =  AttrVal( 'global', 'backupdir', $restoredirn ) ;
	$pfad.="/MSwitch/";
    open( BACKUPDATEI, "<" . $pfad . $string )
      || return "no Backupfile found!";
    while (<BACKUPDATEI>) {
        $Zeilen .= $_;
    }
    close(BACKUPDATEI);
    return $Zeilen;
}

####################################################

sub MSwitch_fullrestorelocal(@) {
    my ( $hash, $arg1  ) = @_;
    my $Name   = $hash->{NAME};
    my $string = $arg1;

    if ( $string eq "makefile" ) {
        FW_directNotify( "FILTER=$Name", "#FHEMWEB:WEB", "information(' ')",
            "" );
        FW_directNotify(
            "FILTER=$Name",                                   "#FHEMWEB:WEB",
            "information('Datei wird auf Server angelegt.')", ""
        );
		
		my $pfad =  AttrVal( 'global', 'backupdir', $restoredirn ) ;
		$pfad.="/MSwitch/";
        open( BACKUPDATEI, ">" . $pfad . "MSwitch_Local_Backup.txt" );
        print BACKUPDATEI $data{MSwitch}{localbackup};
        close(BACKUPDATEI);
        $data{MSwitch}{localbackup} = "";
        return;
    }
    $data{MSwitch}{localbackup} .= $arg1;
    return;
}

##############################################################################


sub MSwitch_uploadlocal(@)
{
    my ( $hash, @args  ) = @_;
    my $Name   = $hash->{NAME};
    my $string = $args[0];
	my $filename = $args[1];
    if ( $string eq "makefile" ) {
        FW_directNotify( "FILTER=$Name", "#FHEMWEB:WEB", "information(' ')",
            "" );
        FW_directNotify(
            "FILTER=$Name",                                   "#FHEMWEB:WEB",
            "information('Datei $filename wird auf Server angelegt.')", ""
        );
		
		my $pfad =  AttrVal( 'global', 'backupdir', $restoredirn ) ;
		$pfad.="/MSwitch/";
        open( BACKUPDATEI, ">" . $pfad . $filename );
        print BACKUPDATEI $data{MSwitch}{localbackup};
        close(BACKUPDATEI);
        $data{MSwitch}{localbackup} = "";
        return;
    }
    $data{MSwitch}{localbackup} .= $string;
    return;
}

##############################################################################

sub MSwitch_fullrestore(@) {
    my ( $hash, $arg1 ,$arg2) = @_;
    my $Name    = $hash->{NAME};
    my $string  = $arg1;
    my $Zeilen  = "";
    my $aktname = "", my $devhash;
    my @devicenames;
    my $encoded;
    my $mode = "";
	my $pfad =  AttrVal( 'global', 'backupdir', $restoredirn ) ;
	$pfad.="/MSwitch/";

	if ($arg1 eq "extract")
	{
	$Zeilen = $arg2;
	}
	else
	{
    open( BACKUPDATEI, "<" . $pfad . $string )
      || return "no Backupfile found!";

    while (<BACKUPDATEI>) {
        $Zeilen .= $_;
    }
    close(BACKUPDATEI);
}



#MSwitch_LOG( "test", 0,"ALL MSHEX ".__LINE__ );
$Zeilen=MSwitch_Asc($Zeilen);

#my @output = ();
#	while ($Zeilen =~ /(.{2})/g) {
	#  push @output, $1;
	#}
	#my $newstring;
	#foreach (@output) {
	#	$newstring.=chr(hex $_)	
	#}
	#$Zeilen = $newstring;
    #($Zeilen) =~ s/([a-fA-F0-9]{2})?/chr(hex $1)/eg;
	
	
	
    $data{MSwitch}{$Name}{backupdatei} = $Zeilen;
    my @found = split( /\n/, $Zeilen );

    if ( $found[0] =~ m/#T -> Einzelrestore/ ) {
        FW_directNotify(
            "FILTER=$Name",                        "#FHEMWEB:WEB",
            "information('modus: Einzelrestore')", ""
        );
        $mode = "einzel";
    }
    else {
        FW_directNotify(
            "FILTER=$Name",                      "#FHEMWEB:WEB",
            "information('modus: Fullrestore')", ""
        );
        $data{MSwitch}{runningbackup} = "ja";

        # ÄNDERN nur wenn device vorhanden !
        AnalyzeCommand( $hash, "set TYPE=alexa stop" );
        $mode = "full";

        FW_directNotify( "FILTER=$Name", "#FHEMWEB:WEB",
            "information('Das System wird für den Restore vorbereitet.')",
            "" );
        FW_directNotify(
            "FILTER=$Name",
            "#FHEMWEB:WEB",
"information('Aus Sicherheitsgünden werden verschiedene Dienste gestoppt')",
            ""
        );
        FW_directNotify( "FILTER=$Name", "#FHEMWEB:WEB", "information(' ')",
            "" );
        FW_directNotify(
            "FILTER=$Name",
            "#FHEMWEB:WEB",
"information('MSwitch-Systemvorbereitung: Notifyverarbeitung gestoppt.')",
            ""
        );
        FW_directNotify( "FILTER=$Name", "#FHEMWEB:WEB",
            "information('MSwitch-Systemvorbereitung: Init-Check gestoppt.')",
            "" );
        FW_directNotify(
            "FILTER=$Name",
            "#FHEMWEB:WEB",
            "information('MSwitch-Systemvorbereitung: Load-helper gestoppt.')",
            ""
        );
        FW_directNotify(
            "FILTER=$Name",
            "#FHEMWEB:WEB",
            "information('MSwitch-Systemvorbereitung: Alexadevices gestoppt.')",
            ""
        );
        FW_directNotify( "FILTER=$Name", "#FHEMWEB:WEB", "information(' ')",
            "" );
    }

    $data{MSwitch}{runningbackuperror} = "";

    for (@found) 
	{
        if ( $_ =~ m/#N -> (.*)/ )    # setreading
        {
            $Zeilen = $1;
            $Zeilen =~ s/#\[nl\]/\n/g;
            $aktname = $Zeilen;
			# teste auf vorhandensein -vorhanden -> reset - ansonsten -> define
			my @found_devices = devspec2array("TYPE=MSwitch:FILTER=NAME=$aktname");
			# ##############
			if ( @found_devices > 0)
			{
	
			my $devhash = $defs{$aktname};
			my $cmd ="";
			my $check = "checked";
			MSwitch_Set_ResetDevice($devhash, $aktname, $cmd,$check) ;
		
		 }
		 else
		 {
			
			my $error1 = AnalyzeCommand( $hash, "define " . $aktname . " mswitch" );
            if ( defined($error1) ) 
			{
                $encoded = urlEncode($error1);
                FW_directNotify( "FILTER=$Name", "#FHEMWEB:WEB",
                    "information('!!! Fehler aufgetreten: $encoded')", "" );
                $data{MSwitch}{runningbackuperror} .= "\n - $error1";
            }
			
		 }
            push( @devicenames, $aktname );
        }
    }

    my $devnames = join( '|', @devicenames );
    $data{MSwitch}{$Name}{backupdevices}      = $devnames;
    $data{MSwitch}{$Name}{backupdeviceskompl} = $devnames;

    if ( @devicenames > 0 ) {
        my $timecond = gettimeofday() + 0.1;
        InternalTimer( $timecond, "MSwitch_fullrestore1", $hash );
        FW_directNotify(
            "FILTER=$Name",
            "#FHEMWEB:WEB",
"information('Die Devices wurden erstellt, beginne Datenimport ...')",
            ""
        );
        FW_directNotify( "FILTER=$Name", "#FHEMWEB:WEB", "information(' ')",
            "" );

        return;
    }
    else {
        my $timecond = gettimeofday() + 0.1;
        InternalTimer( $timecond, "MSwitch_fullrestore_end", $hash );
        return;
    }
}

###############################

sub MSwitch_fullrestore1($) {

    my ($hash)      = @_;
    my $Name        = $hash->{NAME};
    my $devnames    = $data{MSwitch}{$Name}{backupdevices};
    my $backupdatei = $data{MSwitch}{$Name}{backupdatei};
    my @devices = split( /\|/, $devnames );
    my $devhash;

    my $aktnametorestore = shift(@devices);
    my $aktname          = "";
    my $Zeilen;
    my $encoded;
    my $notif;

    $notif   = " - Importiere Daten fuer $aktnametorestore";
    $encoded = urlEncode($notif);

    FW_directNotify( "FILTER=$Name", "#FHEMWEB:WEB", "information('$encoded')","" );

    if ( @devices > 0 ) {
        $devnames = join( '|', @devices );
        $data{MSwitch}{$Name}{backupdevices} = $devnames;
    }

    my @found = split( /\n/, $backupdatei );

    for (@found) {
		
		
		
		
		
        if ( $_ =~ m/#N -> (.*)/ )    # setreading
        {
            $Zeilen = $1;
            $Zeilen =~ s/#\[nl\]/\n/g;
            $aktname = $Zeilen;
			delete $data{MSwitch}{$aktname}{Device_Affected_Details};
			delete $data{MSwitch}{$aktname}{TCond};
        }
		


        if ( $aktnametorestore ne $aktname ) {
            next;
        }


if ( $_ =~ m/#UUID -> (.*)/ )    # setreading
        {
            my $aktattr = $1;
			#MSwitch_LOG( "test", 0,"setze uuid n:$aktname / I:$aktattr".__LINE__ );
			$defs{$aktname}{FUUID} = $aktattr;
	
        }


        if ( $_ =~ m/#A (.*) -> (.*)/ )    # setattr
        {
            my $inhalt  = $2;
            my $aktattr = $1;
            next if MSwitch_UI_RetiredAttr($aktattr);
            $inhalt =~ s/#\[nl\]/\n/g;
            $inhalt =~ s/;/;;/g;
            my $cs = "attr $aktname $aktattr $inhalt";
            my $errors = AnalyzeCommandChain( undef, $cs );
            if ( defined($errors) ) {
                $encoded = urlEncode($errors);
                FW_directNotify( "FILTER=$Name", "#FHEMWEB:WEB",
                    "information('!!! Fehler aufgetreten: $encoded')", "" );
                $data{MSwitch}{runningbackuperror} .= "\n - $errors";
            }
        }

        if ( $_ =~ m/#S (.*?) -> (.*)/ )    # setreading
        {
            next if $1 eq "last_exec_cmd";
            next if $1 eq "EVTPART1";
            next if $1 eq "EVTPART2";
            next if $1 eq "EVTPART3";
            next if $1 eq "EVENT";
            next if $1 eq "last_activation_by";
            next if $1 eq "waiting";
            next if $1 eq "Next_Timer";
            next if $1 eq "last_event";

            if ( $2 eq 'undef' || $2 eq '' || $2 eq ' ' ) {
            }
            else {
                my $Zeilen1 = $2;
                my $reading = $1;
                $Zeilen1 =~ s/#\[nl\]/\n/g;
				
				if (
				$reading eq ".Device_Affected_Details_new" ||
				$reading eq ".sysconf"||
				$reading eq ".Trigger_condition"
				)
				{
					
					#MSwitch_LOG( "test", 0,"ALL MSHEX ".__LINE__ );
					$Zeilen1=MSwitch_Hex($Zeilen1);
				}

		 if ($reading eq ".Trigger_condition" && $Zeilen1 eq "no_device")
		 {  
		 next;
		 }
	
                my $cs = "setreading $aktname $reading $Zeilen1";
                my $errors = AnalyzeCommandChain( undef, $cs );
                if ( defined($errors) ) {
                    $encoded = urlEncode($errors);
                    FW_directNotify( "FILTER=$Name", "#FHEMWEB:WEB",
                        "information('!!! Fehler aufgetreten: $encoded')", "" );
                    $data{MSwitch}{runningbackuperror} .=
                      "\n - $aktname: $errors";
                    $data{MSwitch}{runningbackuperror} .=
                      "\n verursachende Zeile:";
                    my $encoded1 = urlEncode($cs);
                    $data{MSwitch}{runningbackuperror} .= "\n   $encoded1";
                }
            }
        }
    }

    MSwitch_UI_RemoveRetiredAttrs($aktnametorestore);

    if ( @devices > 0 ) {
        my $timecond = gettimeofday() + 0.1;
        InternalTimer( $timecond, "MSwitch_fullrestore1", $hash );
    }
    else {
        my $timecond = gettimeofday() + 0.1;
        InternalTimer( $timecond, "MSwitch_fullrestore_end", $hash );
    }
    return;
}

################################
sub MSwitch_fullrestore_end($) {
    my ($hash) = @_;
    my $Name = $hash->{NAME};
    my $devnames   = $data{MSwitch}{$Name}{backupdeviceskompl};
    my @devices    = split( /\|/, $devnames );
    my $anzdevices = @devices;
    my $encoded    = urlEncode( "\n" . $data{MSwitch}{runningbackuperror} );

    $data{MSwitch}{$Name}{backupdeviceskompl} = "";
    $data{MSwitch}{$Name}{backupdevices}      = "";
    $data{MSwitch}{$Name}{backupdatei}        = "";
    $data{MSwitch}{$Name}{runningbackuperror} = "";

    FW_directNotify( "FILTER=$Name", "#FHEMWEB:WEB",
        "information('CLEARSCREEN')", "" );
    FW_directNotify( "FILTER=$Name", "#FHEMWEB:WEB",
        "information('###################################################')",
        "" );
    FW_directNotify(
        "FILTER=$Name",                    "#FHEMWEB:WEB",
        "information('Restore beendet.')", ""
    );
    FW_directNotify(
        "FILTER=$Name",
        "#FHEMWEB:WEB",
"information('Achtung , das MSwitch-Modul befindet sich in einem Restoremodus und ist nicht funktionsfähig.')",
        ""
    );
    FW_directNotify(
        "FILTER=$Name",
        "#FHEMWEB:WEB",
"information('Bitte ein fhem.save dürchführen und Fhem neu starten ')",
        ""
    );
    FW_directNotify( "FILTER=$Name", "#FHEMWEB:WEB", "information(' ')", "" );
    FW_directNotify( "FILTER=$Name", "#FHEMWEB:WEB",
        "information('es wurden $anzdevices Devices wiederhergestellt')", "" );

    for (@devices) {
        FW_directNotify( "FILTER=$Name", "#FHEMWEB:WEB",
            "information(' - $_')", "" );
    }

    FW_directNotify( "FILTER=$Name", "#FHEMWEB:WEB", "information(' ')", "" );
    FW_directNotify(
        "FILTER=$Name",                                      "#FHEMWEB:WEB",
        "information('Folgende Fehler sind aufgetreten: ')", ""
    );
    FW_directNotify( "FILTER=$Name", "#FHEMWEB:WEB", "information('$encoded')",
        "" );
    FW_directNotify( "FILTER=$Name", "#FHEMWEB:WEB", "information(' ')", "" );
    FW_directNotify( "FILTER=$Name", "#FHEMWEB:WEB",
        "information('###################################################')",
        "" );

 FW_directNotify( "FILTER=$Name", "#FHEMWEB:WEB",
        "information('   ')",
        "" );
		
		
		
    unlink( $restoredir . "MSwitch_Local_Backup.txt" );
	
	
	
	  FW_directNotify( "FILTER=$Name", "#FHEMWEB:WEB",
        "information('Neuinitialisierung aller Mswitches:')",
        "" );

	
	my @found_devices = devspec2array("TYPE=MSwitch");
	
	for (@found_devices) {
		
		FW_directNotify( "FILTER=$Name", "#FHEMWEB:WEB",
        "information('Initialisiere $_:')",
        "" );
			
	my $bridge = ReadingsVal( $_, '.Distributor', 'undef' );
	my $dhash  = $defs{$_};
    if ( $bridge ne "undef" ) {
        my @test = split( /\n/, $bridge );
         for my $testdevices (@test) {
             my ( $key, $val ) = split( /=>/, $testdevices );
             $dhash->{helper}{eventtoid}{$key} = $val;
         }
	 }
	}
	
	
    return;
}
################################

sub MSwitch_Getsupport($) {
    my ($hash) = @_;
    my $Name   = $hash->{NAME};
    my $out    = '';
    my $startmessage = $data{MSwitch}{startmessage};
	
	$startmessage =~ s/\n/\\n/g;
	
	 
	
	#
	$out .= "Modulversion: $version\\n";
    $out .= "Datenstruktur: $vupdate\\n";
    $out .= "\\n----- Systemstart -----\\n";
	
	
    $out .= $startmessage;

    $out .= "\\n----- Devicename -----\\n";
    $out .= "$Name\\n";
	
    $out .= "\\n----- Attribute -----\\n";
     my %keys;

       for my $attrdevice ( keys %{ $attr{$Name} } )    #geht
      {
		  
		  
		  
		  
           my $tmp = AttrVal( $Name, $attrdevice, '' );
		   
		   $tmp =~ s/\n/\\n/g;
		   
           $out .= "Attribut $attrdevice: " . $tmp . "\\n";
		   
		   
		   #MSwitch_LOG( $Name, 0,"FOUNDLOG > $tmp")
		   
      }
	;

     $out .= "\\n----- Trigger -----\\n";
	
     $out .= "Trigger device:  ";
     my $tmp = ReadingsVal( $Name, '.Trigger_device', 'nicht definiert' );
	 $tmp = "kein Trigger definiert " if $tmp eq "no_trigger";
     $out .= "$tmp\\n";
	
     $out .= "Trigger time: ";
     $tmp = ReadingsVal( $Name, '.Trigger_time', 'kein Timer definiert' );
	 $tmp = "kein Timer definiert " if $tmp eq "no_trigger";
     $tmp =~ s/~/ /g;
     $out .= "$tmp\\n";
	
	
	
	
	
	
	
     $out .= "Trigger condition: ";
     $tmp = ReadingsVal( $Name, '.Trigger_condition', 'undef' );
	
	 $tmp = MSwitch_Load_Tcond($hash);
	
	 $tmp = "keine Triggercondition definiert " if $tmp eq "undef";
     $out .= "$tmp\\n";
	
     $out .= "Trigger Device Global Whitelist: ";
     $tmp = ReadingsVal( $Name, '.Trigger_Whitelist', 'undef' );
	 $tmp = "keine Trigger_Whitelist definiert " if $tmp eq "undef";
     $out .= "$tmp\\n";
	
     $out .= "\\n----- Trigger Details -----\\n";
     $out .= "Trigger cmd1: ";
     $tmp = ReadingsVal( $Name, '.Trigger_on', 'no_trigger' );
	 $tmp = "nicht definiert " if $tmp eq "no_trigger";
     $out .= "$tmp\\n";
	
     $out .= "Trigger cmd2: ";
     $tmp = ReadingsVal( $Name, '.Trigger_off', 'no_trigger' );
	 $tmp = "nicht definiert " if $tmp eq "no_trigger";
     $out .= "$tmp\\n";
	
	
	
	
	
	
     $out .= "Trigger cmd3: ";
     $tmp = ReadingsVal( $Name, '.Trigger_cmd_on', 'no_trigger' );
	 $tmp = "nicht definiert " if $tmp eq "no_trigger";
     $out .= "$tmp\\n";
	
     $out .= "Trigger cmd4: ";
     $tmp = ReadingsVal( $Name, '.Trigger_cmd_off', 'no_trigger' );
	 $tmp = "nicht definiert " if $tmp eq "no_trigger";
     $out .= "$tmp\\n";
	
     $out .= "\\n----- Bridge Details -----\\n";
     $tmp = ReadingsVal( $Name, '.Distributor', 'undef' );
	 $tmp = "keine Bridge definiert " if $tmp eq "undef";
     #$tmp =~ s/\n/#[nl]/g;
	 $tmp =~ s/\n/\\n/g;

     $out .= "$tmp\\n";




     my %savedetails = MSwitch_makeCmdHash($Name);
     $out .= "\\n----- Device Actions -----\\n";
	 my @affecteddevices =MSwitch_Load_Details($hash);
	 $out .= "keine Deviceactions definiert " if @affecteddevices < 1;
    for (@affecteddevices) {
		
		
		$_ =~ s/\n/\\n/g;
		
        my @devicesplit = split( /#\[NF\]/, $_ );
		
        $devicesplit[4] =~ s/'/\\'/g;
        $devicesplit[5] =~ s/'/\\'/g;
        $devicesplit[1] =~ s/'/\\'/g;
        $devicesplit[3] =~ s/'/\\'/g;
        $out .= "\\nDevice: " . $devicesplit[0] . "\\n";
		$out .= "--------------------------------\\n";
		$out .= "cmd1:\\n " . $devicesplit[1] . " " . $devicesplit[3] . "\\n";
		$out .= "cmd2:\\n " . $devicesplit[2] . " " . $devicesplit[4] . "\\n";
        $out .= "cmd1 delay: " . $devicesplit[7] . "\\n";
        $out .= "cmd2 delay: " . $devicesplit[8] . "\\n";
        $out .= "repeats: " . $devicesplit[11] . "\\n";
        $out .= "repeats delay: " . $devicesplit[12] . "\\n";
        $out .= "priority: " . $devicesplit[13] . "\\n";
        $out .= "id: " . $devicesplit[14] . "\\n";
        $out .= "comment: " . $devicesplit[15] . "\\n";
		$out .= "cmd1 exit: " . $devicesplit[16] . "\\n";
        $out .= "cmd2 exit: " . $devicesplit[17] . "\\n";
    }

    $out =~ s/#\[sp\]/ /g;
  #  #$out =~ s/#\[nl\]/\n/g;
	$out =~ s/\(DAYS\)/|/g;

	   
	# entfernt speicherdaten
	   
	$out =~ s/-AbsCmd2//g;
	$out =~ s/-AbsCmd1//g;


	$out .= "--------------------------------\\n\\n";
	$out .="define ".$Name." mswitch HEX ".MSwitch_backup_this( $hash, "support" );
	
	 # $out =~ s/\[NEWLINWE\]/\\n/g;
	 $out =~ s/'/&#39;/g;
	 $out =~ s/"/&#34;/g;
     $out =~ s/&#160/&#38;nbsp;/g;

    asyncOutput( $hash->{CL},
			"<html><center>Bei Supportanfragen bitte untenstehene Datei anhängen.<br>"
			."<input type=\"button\" value=\"Copy to Clipboard\" "
			."style=\"text-align: center; background-color: Transparent;  font-size: 0.6em; height: 18px; width: #150px;\" "
			."onclick=\" javascript:"
			."var t = document.getElementById(\\\'edit1\\\');"
			."t.select();"
			."document.execCommand(\\\'copy\\\');"
			."\">"
			."<textarea name=\"edit1\" id=\"edit1\" rows=\""
          . "400\" cols=\"220\" STYLE=\"font-family:Arial;font-size:9pt;\">"
          . $out
          . "</textarea><br></html>" );
    return;
}
##################

sub MSwitch_Getconfig($$) {
    my ( $hash, $arg ) = @_;
    MSwitch_backup_this( $hash, "getconfig" );
    return;
	
	 }
##########################################

sub MSwitch_Getraw($) {
        my ($hash) = @_;#
        my $raw = MSwitch_backup_this( $hash, "getraw" );
        return $raw;
}

#######################################################
sub MSwitch_Sysextension($) {
    my ($hash) = @_;
    my $Name   = $hash->{NAME};
    my $count  = 30;
	my $out = MSwitch_Asc(ReadingsVal( $Name, '.sysconf', '' ));

#MSwitch_LOG( $Name, 0,"$out");


#

	$out =~ s/\n/[NEWLINWE]/g;
	#$out =~ s/\\n/&#92n/g;	

$out =~ s/\\/&#92/g;
	
	$out =~ s/\[NEWLINWE\]/\\n/g;
	
	
	
	
	$out =~ s/'/&#39;/g;
	$out =~ s/"/&#34;/g;
	$out =~ s/\//&#47/g;
    $out =~ s/&#160/&#38;nbsp;/g;
	
	
	
# $out =~ s/\n$/\\n/g;

#$out =~ s/\n$/\\n/g;



#MSwitch_LOG( $Name, 6,"FOUNDSYS > $out");




	asyncOutput( $hash->{CL},
			"<html><center>Code (Html/Javascript) wird unmittelbar unter DeviceOverview eingebettet<br>"
			."<input type=\"button\" value=\"Copy to Clipboard\" "
			."style=\"text-align: center; background-color: Transparent;  font-size: 0.6em; height: 18px; width: #150px;\" "
			."onclick=\" javascript:"
			."var t = document.getElementById(\\\'sys\\\');"
			."t.select();"
			."document.execCommand(\\\'copy\\\');"
			."\">"
			."&nbsp;<input type=\"button\" style=\"text-align: center; background-color: Transparent;  font-size: 0.6em; height: 18px; width: #150px;\" value=\"save changes\" onclick=\" javascript: savesys(document.querySelector(\\\'#sys\\\').value) \"><br>"
			
			."<textarea name=\"sys\" id=\"sys\" rows=\""
          . "$count\" cols=\"220\" STYLE=\"font-family:Arial;font-size:9pt;\">"
          . $out
          . "</textarea><br></html>"
    );
    return;
}

################################################
sub MSwitch_savesys($$) {
    my ( $hash, $cont ) = @_;
    my $name = $hash->{NAME};
    if ( !defined $cont ) { $cont = ""; }
    if ( $cont ne '' ) {
		# daten kommen bereits hexcodiert
        readingsSingleUpdate( $hash, '.sysconf',$cont, 0 );
    }
    else {
        fhem("deletereading $name .sysconf");
    }
	delete $data{MSwitch}{$name}{TCond};
	delete $data{MSwitch}{$name}{Device_Affected_Details};
    return;
}
################################################
sub MSwitch_saveconf($$) {
    my ( $hash, $cont ) = @_;
    my $name     = $hash->{NAME};
    my $contcopy = $cont;

    delete $data{MSwitch}{devicecmds1};
    delete $data{MSwitch}{last_devicecmd_save};
    delete $hash->{READINGS};

    # configfile muss abgelegt werden !!!

    $data{MSwitch}{$name}{backupdatei} = $cont;
    my $ret = MSwitch_restore_this( $hash, "configfile" );

    ################# helperkeys abarbeiten #######

    readingsSingleUpdate( $hash, ".V_Check", $vupdate, 0 );

    delete $hash->{helper}{safeconf};
    delete $hash->{helper}{mode};
    ##############################################
    MSwitch_set_dev($hash);

    delete $hash->{helper}{config};
    fhem("deletereading $name EVENTCONF");

    # timrer berechnen
    MSwitch_Createtimer($hash);

    # eventtoid einlesen
    delete $hash->{helper}{eventtoid};
    MSwitch_LoadDistributor($hash, $name);
    return;
}

#################################

sub MSwitch_Execute_randomtimer($) {
    my ($hash) = @_;
    my $Name = $hash->{NAME};
    my $showevents = AttrVal( $Name, "MSwitch_generate_Events", 0 );
    if ( AttrVal( $Name, 'MSwitch_Debug', '0' ) ne "0" ) { $showevents = 1 }
    my $param = AttrVal( $Name, 'MSwitch_RandomTime', '0' );
    my $min = substr( $param, 0, 2 ) * 3600;
    $min = $min + substr( $param, 3, 2 ) * 60;
    $min = $min + substr( $param, 6, 2 );
    my $max = substr( $param, 9, 2 ) * 3600;
    $max = $max + substr( $param, 12, 2 ) * 60;
    $max = $max + substr( $param, 15, 2 );
    my $sekmax = $max - $min;
    my $ret    = $min + int( rand $sekmax );
	
	$showevents = MSwitch_checkselectedevent( $hash, "Randomtimer" );
    readingsSingleUpdate( $hash, "Randomtimer", $ret, $showevents );
    return $ret;
}
############################################
sub MSwitch_replace_delay($$) {
    my ( $hash, $timerkey ) = @_;
	
	
	#$timerkey = "16:00:00";
	
	
    my $name  = $hash->{NAME};
    my $time  = time;
    my $ltime = TimeNow();
    my ( $aktdate, $akttime ) = split / /, $ltime;

    my $hh = ( substr( $timerkey, 0, 2 ) );
    my $mm = ( substr( $timerkey, 3, 2 ) );
    my $ss = ( substr( $timerkey, 6, 2 ) );

    my $referenz = time_str2num("$aktdate $hh:$mm:$ss");

    if ( $referenz < $time ) {
        $referenz += 86400;
    }
    if ( $referenz >= $time ) {
    }
    $referenz = $referenz - $time;
    return $referenz;
}
############################################################
sub MSwitch_repeat($) {

    my ( $msg, $name ) = @_;

    # 4 - on / off

    my $incomming = $msg;
    my @msgarray = split( /\|/, $incomming );
    $name = $msgarray[1];

    # Return without any further action if the module is disabled
    return "" if ( IsDisabled($name) );

    if ( !exists $defs{$name} ) {
        return;
    }

    my $hash   = $defs{$name};
    my $time   = $msgarray[2];
    my $cs     = $msgarray[0];
    my $device = $msgarray[3];

    if ( !defined $device ) {
        return;
    }

    my $cmd = $msgarray[4];

    my %devicedetails = MSwitch_makeCmdHash($name);
	
	
	MSwitch_LOG( $name, 6,"\n ".localtime."\n---------- Moduleinstieg > MSwitch_repeat ----------\n- incomming: $incomming ");

    my $conditionkey = $device . "_condition" . $cmd;
    my $repconkey    = $device . "_repeatcondition";
    my $docheck      = $devicedetails{$repconkey};
    #
    if ( $docheck eq "1" ) {
        my $execute = "true";

        $execute =
          MSwitch_checkcondition( $devicedetails{$conditionkey}, $name, "" )
          if $devicedetails{$conditionkey} ne '';
        if ( $execute ne "true" ) {
            MSwitch_LOG( $name, 6,"-> Repeat abgebrochen , Bedingung nicht erfüllt L:" . __LINE__ );
            return;
        }
    }
    $cs =~ s/\n//g;
    $cs =~ s/MSwitch_Self/$name/g;
    if ( $cs =~ m/set (.*)(MSwitchtoggle)(.*)/ ) {
        $cs = MSwitch_toggle( $hash, $cs );
    }

    if ( AttrVal( $name, 'MSwitch_Debug', "0" ) ne '2' ) {
        MSwitch_LOG( $name, 6,"-> Befehlswiederholungen ausgeführt: $cs  L:" . __LINE__ );
        if ( $cs =~ m/{.*}/ ) {
            $cs = MSwitch_dec( $hash, $cs );
            {
                no warnings;
                eval($cs);
            }
            if ($@) {
                MSwitch_LOG( $name, 1,
                    "$name MSwitch_repeat: ERROR $cs: $@ " . __LINE__ );
            }
        }
        else {
            $cs = MSwitch_dec( $hash, $cs );

            my $errors = AnalyzeCommandChain( undef, $cs );
            if ( defined($errors) ) {
                MSwitch_LOG( $name, 1,
                    "$name Absent_repeat $cs: ERROR : $errors -> Comand: $cs" );
            }
        }
    }

    else {
        MSwitch_LOG( $name, 6,"-> nicht ausgeführte Befehlswiederholungen (Debug2): $cs  L:" . __LINE__ );

    }
    delete $hash->{helper}{repeats}{$time};
    return;
}

####################

sub MSwitch_RestartselftriggerTimer(@) {

    my ($hash) = @_;
    my $Name = $hash->{NAME};
    return "" if ( IsDisabled($Name) );

    my $selftrigger = $hash->{helper}{restartseltrigger};
    delete $hash->{helper}{restartseltrigger};
    $hash->{helper}{selftriggermode} =
      AttrVal( $Name, 'MSwitch_Selftrigger_always', 0 );

    MSwitch_Check_Event( $hash, $selftrigger );
    delete $hash->{helper}{selftriggermode};
    return;
}

###################

sub MSwitch_Restartselftrigger(@) {

    my ($hash)   = @_;
    my $Name     = $hash->{NAME};
    my $timecond = gettimeofday() + 0.1;
    InternalTimer( $timecond, "MSwitch_RestartselftriggerTimer", $hash );
    return;
}

######################

sub MSwitch_Restartcmdnew($) {

    my $incomming = $_[0];
    my ( $timecondition, $name ) = split( /-/, $incomming );
    my $hash = $modules{MSwitch}{defptr}{$name};
    my $showevents = AttrVal( $name, "MSwitch_generate_Events", 0 );
    if ( AttrVal( $name, 'MSwitch_Debug', '0' ) ne "0" ) { $showevents = 1 }
    return "" if ( IsDisabled($name) );
    $hash->{MSwitch_Eventsave} = 'unsaved';

    # checke versionskonflikt der datenstruktur
    if ( ReadingsVal( $name, '.V_Check', $vupdate ) ne $vupdate ) {
        my $ver = ReadingsVal( $name, '.V_Check', '' );
        MSwitch_LOG( $name, 1, "$name: Versionskonflikt - aktion abgebrochen" );
        return;
    }
	
	MSwitch_LOG( $name, 6,"\n ".localtime."\n---------- Moduleinstieg > SUB_Restartcmd ----------\n- verzögerte Befehlswiederholungen ausgeführt: $incomming  ");

    if ( !exists $hash->{helper}{delaydetails}{$timecondition}{cmd} ) {

        MSwitch_LOG( $name, 5, "ABBRUCH FILE not Found" );

        MSwitch_LOG( $name, 5,
            "delaydeteils: " . $hash->{helper}{delaydetails}{$timecondition} );

        return;
    }

    my $cs = $hash->{helper}{delaydetails}{$timecondition}{cmd};
    $cs =~ s/##/,/g;

	MSwitch_LOG( $name, 6, "-> restarted CMD  -> " . $cs );

    my $conditionkey = $hash->{helper}{delaydetails}{$timecondition}{check};
    my $event        = $hash->{helper}{delaydetails}{$timecondition}{Indikator};
    my $device       = $hash->{helper}{delaydetails}{$timecondition}{device};
    my $cmdzweig     = $hash->{helper}{delaydetails}{$timecondition}{state};
    my $delaytime    = $timecondition;

    my %devicedetails = MSwitch_makeCmdHash($name);

    if ( AttrVal( $name, 'MSwitch_RandomNumber', '' ) ne '' ) {
        MSwitch_Createnumber1($hash);
    }

    ### teste auf condition
    my $execute = "true";
    $devicedetails{$conditionkey} = "nocheck" if $conditionkey eq "nocheck";
    if ( $conditionkey ne 'nocheck' )    # msgarray[2]
    {
        $execute = MSwitch_checkcondition( $devicedetails{$conditionkey}, $name,
            $event );
    }

    my $toggle = '';
    if ( $execute eq 'true' ) {

        if ( $cs =~ m/set (.*)(MSwitchtoggle)(.*)/ ) {
            $toggle = $cs;
            $cs = MSwitch_toggle( $hash, $cs );
        }

        my $x = 0;

        if ( $devicedetails{ $device . '_repeatcount' } ) {
            while ( $devicedetails{ $device . '_repeatcount' } =~
                m/\[(.*)\:(.*)\]/ )
            {
                $x++;    # notausstieg notausstieg
                last if $x > 20;    # notausstieg notausstieg
                my $setmagic = ReadingsVal( $1, $2, 0 );
                $devicedetails{ $device . '_repeatcount' } = $setmagic;
            }
        }

        if ( $devicedetails{ $device . '_repeattime' } ) {
            $x = 0;
            while (
                $devicedetails{ $device . '_repeattime' } =~ m/\[(.*)\:(.*)\]/ )
            {
                $x++;               # notausstieg notausstieg
                last if $x > 20;    # notausstieg notausstieg
                my $setmagic = ReadingsVal( $1, $2, 0 );
                $devicedetails{ $device . '_repeattime' } = $setmagic;
            }
        }

        if ( !defined $devicedetails{ $device . '_repeatcount' } ) {
            $devicedetails{ $device . '_repeatcount' } = 0;
        }
        if ( !defined $devicedetails{ $device . '_repeattime' } ) {
            $devicedetails{ $device . '_repeattime' } = 0;
        }

        if ( $devicedetails{ $device . '_repeatcount' } eq "undefined" ) {
            $devicedetails{ $device . '_repeatcount' } = 0;
        }
        if ( $devicedetails{ $device . '_repeattime' } eq "undefined" ) {
            $devicedetails{ $device . '_repeattime' } = 0;
        }

        ######################################
        if (   defined $devicedetails{ $device . '_repeatcount' }
            && defined $devicedetails{ $device . '_repeattime' }
            && AttrVal( $name, 'MSwitch_Expert', "0" ) eq '1'
            && $devicedetails{ $device . '_repeatcount' } > 0
            && $devicedetails{ $device . '_repeattime' } > 0 )
        {
            my $i;
            for (
                $i = 1 ;
                $i <= $devicedetails{ $device . '_repeatcount' } ;
                $i++
              )
            {
                my $msg = $cs . "|" . $name;
                if ( $toggle ne '' ) {
                    $msg = $toggle . "|" . $name;
                }
                my $timecond = gettimeofday() +
                  ( ( $i + 1 ) * $devicedetails{ $device . '_repeattime' } );
                $msg = $msg . "|" . $timecond . "|$device|$cmdzweig";    #on/off
                $hash->{helper}{repeats}{$timecond} = "$msg";
                MSwitch_LOG( $name, 6,"-> Setze Befehlswiederholung $timecond" );
                InternalTimer( $timecond, "MSwitch_repeat", $msg );
            }
        }

        my $todec = $cs;
		my $msg;
		

        if ( AttrVal( $name, 'MSwitch_Debug', "0" ) eq '2' ) 
		{
            MSwitch_LOG( $name, 6, "-> Befehlsausführung -> " . $cs );
        }
        else 
		{
			if ( $cs =~ m/^\{/ )
			{
                $cs =~ s/\[SR\]/\|/g;
                MSwitch_LOG( $name, 6,"-> finale verzögerte Befehlsausführung auf Perlebene:\n\n$cs\n\n");
					{
						$cs = MSwitch_dec( $hash, $cs );
						$cs = MSwitch_makefreecmd( $hash, $cs );
						$msg = $cs;
						no warnings;
						eval($cs);
					}
                if ($@) 
					{ 
					MSwitch_LOG( $name, 1,"$name MSwitch_Set: ERROR $cs: $@ " . __LINE__ );
					}
            }
            else 
			{
				
				my $errors;
                MSwitch_LOG( $name, 6, "-> finale verzögerte Befehlsausführung auf Fhemebene:\n\n$cs\n\n");
				if ( AttrVal( $name, 'MSwitch_CMD_processing', $cmdprocessing ) eq "block" )
							{			
									MSwitch_LOG( $name, 6,"execute command BLOCKMODE-> $cs " . __LINE__ ."\n");	
									$cs = MSwitch_dec( $hash, $cs );
									$errors = AnalyzeCommandChain( undef, $cs );
									$msg=$cs;
							}


				if ( AttrVal( $name, 'MSwitch_CMD_processing', $cmdprocessing ) eq "line" )
							{		
							
								MSwitch_LOG( $name, 6,"execute command LINEMODE-> $device " . __LINE__ );		
								my @lines = split( /;/, $cs );	
								MSwitch_LOG( $name, 6,"LINES-> @lines " . __LINE__ );		
								 for my $einzelline (@lines) 
								 {
									MSwitch_LOG( $name, 6,"LINE -> $einzelline " . __LINE__ );		
									$einzelline = MSwitch_dec( $hash, $einzelline );
									$errors = AnalyzeCommandChain( undef, $einzelline );
									$msg.=$einzelline.";";
								 }
								 
							}

			   if ( defined($errors) and $errors ne "OK" )
				{

                    if ( $cs =~ m/^get.*/ ) 
					{
                        MSwitch_PerformGetRequest( $hash, $errors );
                    }
                    else 
					{
                        MSwitch_LOG( $name, 1,"$name MSwitch_Restartcmd :Fehler bei Befehlsausfuehrung  ERROR -$errors- ". __LINE__ );
                    }
                }
            }
        }

        if ( length($msg) > 100
            && AttrVal( $name, 'MSwitch_Debug', "0" ) ne '4' )
        {
            $msg = substr( $msg, 0, 100 ) . '....';
        }
		$showevents = MSwitch_checkselectedevent( $hash, "last_exec_cmd" );
        readingsSingleUpdate( $hash, "last_exec_cmd", $msg, $showevents )if $cs ne '';
    }


MSwitch_LOG( $name, 6, "-> Remove Delyadetails");

    #RemoveInternalTimer($delaytime);
    delete $hash->{helper}{delaydetails}{$delaytime};

    # foreach my $a ( keys %{ $hash->{helper}{delaydindikator} } ) {
        # if ( $hash->{helper}{delaydindikator}{$a} eq $delaytime ) {
            # delete( $hash->{helper}{delaydindikator}{$a} );
        # }
    # }

    # foreach my $a ( keys %{ $hash->{helper}{delaynames} } ) {
        # if ( $hash->{helper}{delaynames}{$a} eq $delaytime ) {
            # delete( $hash->{helper}{delaynames}{$a} );
        # }
    #}
    return;
}

###############################
sub MSwitch_Safemode($) {
    my ($hash) = @_;
    my $Name = $hash->{NAME};

    my $aktmode = AttrVal( $Name, 'MSwitch_Safemode', $startsafemode );
	my $showevents;
    return if $aktmode == 0;
    my $time1 = gettimeofday();
    my $count = 0;

    my $timehash = $hash->{helper}{savemode};

    for my $a ( keys %$timehash ) {
        $count++;
        if ( $a < $time1 - $savemodetime )    #
        {
            delete $hash->{helper}{savemode}{$a};
            $count -= 1;
        }
    }

    $hash->{helper}{savemode}{$time1} = $time1;

    if ( $count > $savecount && $aktmode == 1 ) {

        MSwitch_LOG( $Name, 1,
                "Das Device "
              . $Name
              . " wurde automatisch deaktiviert ( Safemode 1 )" );
		
        $hash->{helper}{savemodeblock}{blocking} = 'on';
        readingsSingleUpdate( $hash, "Safemode", 'on', 1 );
        MSwitch_Delete_Delay( $hash, 'all' );
        MSwitch_Clear_timer($hash);
        readingsSingleUpdate( $hash, "state", 'disabled(safemode)', 1 );
        $attr{$Name}{disable} = '1';
    }

    if ( $count > $savecount && $aktmode == 2 ) {

		MSwitch_LOG( $Name, 6,"----------  SUB MSwitch_Safemode ----------");
        MSwitch_LOG( $Name, 1,
                "Das Device "
              . $Name
              . " wurde automatisch für $savemode2block sekunden blockiert ( Safemode 2 )"
        );

        MSwitch_LOG( $Name, 6,
                "-> Das Device "
              . $Name
              . " wurde automatisch für $savemode2block sekunden blockiert ( Safemode 2 )"
        );

        $hash->{helper}{statistics}{safemode_2_blocking_on}++
          if $statistic == 1;    #statistik


$showevents = MSwitch_checkselectedevent( $hash, "waiting" );
        readingsSingleUpdate( $hash, "waiting", ( time + $savemode2block ),$showevents );
    }

    return;
}

####################

sub MSwitch_Createnumber($) {
    my ($hash) = @_;
    my $Name = $hash->{NAME};
    my $showevents = AttrVal( $Name, "MSwitch_generate_Events", 0 );
    if ( AttrVal( $Name, 'MSwitch_Debug', '0' ) ne "0" ) { $showevents = 1 }
    my $number = AttrVal( $Name, 'MSwitch_RandomNumber', '' ) + 1;
    my $number1 = int( rand($number) );
	
	$showevents = MSwitch_checkselectedevent( $hash, "RandomNr" );
    readingsSingleUpdate( $hash, "RandomNr", $number1, $showevents );
    return;
}
################################
sub MSwitch_Createnumber1($) {
    my ($hash) = @_;
    my $Name = $hash->{NAME};
    my $showevents = AttrVal( $Name, "MSwitch_generate_Events", 0 );
    if ( AttrVal( $Name, 'MSwitch_Debug', '0' ) ne "0" ) { $showevents = 1 }
    my $number = AttrVal( $Name, 'MSwitch_RandomNumber', '' ) + 1;
    my $number1 = int( rand($number) );
	$showevents = MSwitch_checkselectedevent( $hash, "RandomNr1" );
    readingsSingleUpdate( $hash, "RandomNr1", $number1, $showevents );
    return;
}

#########################
sub MSwitch_EventBulk($$$$) {
    my ( $hash, $event, $update, $from ) = @_;

    # übergabe event ist altbestand / löschen
    my $name = $hash->{NAME};

    if ( AttrVal( $name, 'MSwitch_generate_Events', '0' ) ne "0" ) {
        $update = 1;
    }

    return if !defined $hash;
    if ( $hash eq "" ) { return; }

    my $evtfull = $hash->{helper}{evtparts}{evtfull};
    $event = $hash->{helper}{evtparts}{event};
    my $evtparts1   = $hash->{helper}{evtparts}{evtpart1};
    my $evtparts2   = $hash->{helper}{evtparts}{evtpart2};
    my $evtparts3   = $hash->{helper}{evtparts}{evtpart3};
    my $Eventupdate = 1;
	my $showevents;
    my $diff        = int(time) - $fhem_started;
    if ( $diff < 60 || $init_done != 1 ) {
        $update      = 0;
        $Eventupdate = 0;
    }

    my $encoded = urlEncode($evtfull);
    FW_directNotify( "FILTER=$name", "#FHEMWEB:WEB", "writeevent('$encoded')",
        "" );

	$showevents = MSwitch_checkselectedevent( $hash, "EVTFULL" );
    readingsSingleUpdate( $hash, "EVTFULL",  $evtfull,$showevents );
	
	$showevents = MSwitch_checkselectedevent( $hash, "EVENT" );	
    readingsSingleUpdate( $hash, "EVENT",    $event ,$showevents);
	
	$showevents = MSwitch_checkselectedevent( $hash, "EVTPART1" );	
    readingsSingleUpdate( $hash, "EVTPART1", $evtparts1,$showevents );
	
	$showevents = MSwitch_checkselectedevent( $hash, "EVTPART2" );	
    readingsSingleUpdate( $hash, "EVTPART2", $evtparts2 ,$showevents);
	
	$showevents = MSwitch_checkselectedevent( $hash, "EVTPART3" );	
    readingsSingleUpdate( $hash, "EVTPART3", $evtparts3 ,$showevents);

    return;
}
##########################################################
# setzt reihenfolge und testet ID
sub MSwitch_priority(@) {
    my ( $hash, $execids, @devices ) = @_;
    my $name = $hash->{NAME};
    my @execids = split( /,/, $execids );

    if ( AttrVal( $name, 'MSwitch_Expert', "0" ) ne '1' ) {
        return @devices;
    }
    my %devicedetails = MSwitch_makeCmdHash($name);
    my %new;
    for my $device (@devices) {

        # $execids beinhaltet auszuführende ids gesetzt bei init
        my $key1 = $device . "_id";

        if ( !grep { $_ eq $devicedetails{$key1} } @execids ) {

            next;
        }
        my $key  = $device . "_priority";
        my $prio = $devicedetails{$key};
        $new{$device} = $prio;
        $hash->{helper}{priorityids}{$device} = $prio;
    }
    my @new = %new;

    my @newlist;
    for my $key ( sort { $new{$a} <=> $new{$b} } keys %new ) {
        if ( $key ne "" && $key ne " " ) {
            push( @newlist, $key );
            my $key = $key . "_priority";

        }
    }
    my $anzahl = @newlist;

    @devices = @newlist if $anzahl > 0;
    @devices = ()       if $anzahl == 0;
    return @devices;
}
##########################################################
# setzt reihenfolge und testet ID
sub MSwitch_sort(@) {
    my ( $hash, $typ, @devices ) = @_;
    my $name = $hash->{NAME};

    my %devicedetails = MSwitch_makeCmdHash($name);
    my %new;
    for my $device (@devices) {

        my $key  = $device . $typ;
        my $prio = $devicedetails{$key};
        $new{$device} = $prio;
    }
    my @new = %new;
    my @newlist;
    for my $key ( sort { $new{$a} <=> $new{$b} } keys %new ) {
        if ( $key ne "" && $key ne " " ) {
            push( @newlist, $key );
        }
    }
    my $anzahl = @newlist;

    @devices = @newlist if $anzahl > 0;
    return @devices;
}
##########################################################
sub MSwitch_set_dev($) {

    #PROTO
    # setzt NOTIFYDEF
    my ($hash) = @_;
    my $name = $hash->{NAME};
    my $not = ReadingsVal( $name, '.Trigger_device', '' );
    if ( $not ne 'no_trigger' ) {
		MSwitch_LOG( $name, 6,"-> not $not");
        if ( $not eq "all_events" ) 
		{
            delete $hash->{NOTIFYDEV};
            my $argument = ReadingsVal( $name, '.Trigger_Whitelist', '' );
			MSwitch_LOG( $name, 6,"-> argument $argument");
            if ( $argument ne '' ) 
			{
                if ( $argument =~ m/\[(.*)\:(.*)\]/ ) 
				{
					
					$argument =~ s/\$SELF/$name/g;
					
                    $argument = MSwitch_check_setmagic_i( $hash, $argument );
                }
                $hash->{NOTIFYDEV} = $argument;
            }
        }
        elsif ( $not eq "MSwitch_Self" ) 
		{
            $hash->{NOTIFYDEV} = $name;

        }
        else {
            $hash->{NOTIFYDEV} = $not;
        }
    }
    else {
        $hash->{NOTIFYDEV} = 'no_trigger';
    }
}
################################################################
sub MSwitch_clearlog($) {
    my ( $hash, $cs ) = @_;
    my $name = $hash->{NAME};
	my $pfad =  AttrVal( 'global', 'logdir', './log/' ) ;
	open( BACKUPDATEI,  ">".$pfad."/MSwitch_debug_$name.log" );
    print BACKUPDATEI "Starte Log\n";    #
    close(BACKUPDATEI);
    return;
}
################################################################

sub MSwitch_setbridge($$) {
    my ( $hash, $bridge ) = @_;
    my $name = $hash->{NAME};

    if ( !defined $bridge ) {
        $bridge = "";
    }
	
    $bridge =~ s/\[NL\]/\n/g;
    $bridge =~ s/\[SP\]/ /g;

    delete $hash->{helper}{eventtoid};

    if ( $bridge eq "" ) {
        fhem("deletereading $name .Distributor");
    }

    readingsSingleUpdate( $hash, ".Distributor", $bridge, 0 );

    my @test = split( /\n/, $bridge );

    for my $testdevices (@test) {
        my ( $key, $val ) = split( /=>/, $testdevices );
        $hash->{helper}{eventtoid}{$key} = $val;
    }
    return;
}
################################################################

sub MSwitch_debug2($$) {
    my ( $hash, $cs ) = @_;
    my $name = $hash->{NAME};
    return if $cs eq '';
	my $pfad =  AttrVal( 'global', 'logdir', './log/' ) ;
	open( my $fh, ">>".$pfad."/MSwitch_debug_$name.log" )|| Log3( $name, 0, "ERROR" );
	print $fh  "$cs\n";
    close $fh;
	my $write =  $cs;
    if ( exists $hash->{helper}{aktivelog}
        && $hash->{helper}{aktivelog} eq 'on' )
    {
        my $encoded = urlEncode($write);
        FW_directNotify( "FILTER=$name", "#FHEMWEB:WEB",
            "writedebug('$encoded')", "" );
    }
    return;
}
##################################
sub MSwitch_LOG($$$) {
    my ( $name, $level, $cs ) = @_;
    my $hash      = $defs{$name};
	
	
	#return if $name ne "Haushaltsstrom";
	
	
    my $showlevel = 6;




    if ( exists $data{MSwitch}{perlteste}{loglevel} ) {

        $showlevel = $data{MSwitch}{perlteste}{loglevel};
    }

    my $logname = $data{MSwitch}{Log};
    if ( $logname eq "all" ) { $logname = $name; }

	if ( $logname ne $name ) {
        return;
    }

    if ((AttrVal( $name, 'MSwitch_Debug', "0" ) eq '2' || AttrVal( $name, 'MSwitch_Debug', "0" ) eq '3')&& ( $level eq $showlevel ) )
    {
		 MSwitch_debug2( $hash, $cs );
        return if $level eq $showlevel;
    }

    $level = 5 if $level eq $showlevel;
    my %UMLAUTE = (
        'Ä' => 'Ae',
        'Ö' => 'Oe',
        'Ü' => 'Ue',
        'ä' => 'ae',
        'ö' => 'oe',
        'ü' => 'ue'
    );
    my $UMLKEYS = join( "|", keys(%UMLAUTE) );

    Log3( $name, $level, $cs );
    return;
}

##############################################################

sub MSwitch_dec($$) {
	my ( $hash, $todec ) = @_;
    my $name    = $hash->{NAME};
	my $org = $todec;

	$todec = MSwitch_dec1( $hash, $todec );

	if ( $todec =~ m/(.*)\[Snippet:(.*?)\](.*)/s )
	{
	$todec = MSwitch_change_snippet( $hash, $todec );

	if ($org ne $todec){	
	$todec = MSwitch_dec1( $hash, $todec );	
	}
	
}
	return $todec;
	
}
	
##############################################################
sub MSwitch_dec1($$) {
    my ( $hash, $todec ) = @_;
    my $name    = $hash->{NAME};
    my $evtfull = "";
    my $event   = "";


   #


MSwitch_LOG( $name, 6,"todec: > $todec".__LINE__);


    if ( exists $hash->{helper}{aktevent} ) {

        $evtfull = $hash->{helper}{aktevent};
        $event   = $hash->{helper}{aktevent};
    }

#ACHTUNG
    if (!defined $event ) { $event = "";}
    my @eventteile = split( /:/, $event, 3 );

#next EVENT if @eventteile > 3;	# keine 4 stelligen events zulassen
#hier kann optiona eine zusammenfassung eingebaut werde ( zusammenfassung nach der 3 stelle

    if ( !defined $eventteile[0] ) { $eventteile[0] = ""; }
    if ( !defined $eventteile[1] ) { $eventteile[1] = ""; }
    if ( !defined $eventteile[2] ) { $eventteile[2] = ""; }

    my $evtparts1 = $eventteile[0];
    my $evtparts2 = $eventteile[1];
    my $evtparts3 = $eventteile[2];

    my $alias = AttrVal( $evtparts1, 'alias', $evtparts1 );



#todec =~ s/#\[pt\]/./g;

    if ( $todec =~ m/^(\{)(.*)(\})/s ) {

        # ersetzung für perlcode
        $todec =~ s/\n//g;
        $todec =~ s/\[\$SELF:/[$name:/g;
        $todec =~ s/MSwitch_Self/$name/g;
    }
    else 
	{
        # ersetzung für fhemcode
        $todec =~ s/\$NAME/$hash->{helper}{evtparts}{device}/g;
        $todec =~ s/\$SELF/$name/g;
        $todec =~ s/\n//g;
        $todec =~ s/#\[wa\]/|/g;
        $todec =~ s/#\[SR\]/|/g;
        $todec =~ s/MSwitch_Self/$name/g;
        $todec =~ s/\$EVTFULL/$evtfull/g;
        $todec =~ s/\$EVTPART3/$evtparts3/g;
        $todec =~ s/\$EVTPART2/$evtparts2/g;
        $todec =~ s/\$EVTPART1/$evtparts1/g;
        $todec =~ s/\$EVENT/$event/g;
        $todec =~ s/\$ALIAS/$alias/g;
    }

    # ersetzung für beide codes
    # setmagic ersetzung
	MSwitch_LOG( $name, 6,"todec1: > $todec".__LINE__);
	
	$todec =~ s/\[FREECMD\]//g;

    ###########################################################################
    ## ersetze gruppenname durch devicenamen
    ## test - nur wenn attribut gesetzt noch einfügen

    if ( AttrVal( $name, 'MSwitch_Device_Groups', 'undef' ) ne "undef" ) {
        my $testgroups = $data{MSwitch}{$name}{groups};
        my @msgruppen  = keys %$testgroups;

        for my $testgoup (@msgruppen) {
            my $x = 0;
            while ( $todec =~ m/(.*)(\s|")($testgoup)(\s|")(.*)/ ) {
                $x++;
                last if $x > 10;
                $todec =
                  $1 . $2 . $data{MSwitch}{$name}{groups}{$testgoup} . $4 . $5;
            }
        }
    }

	$todec = MSwitch_check_setmagic_i($hash,$todec);

MSwitch_LOG( $name, 6,"todec2: > $todec".__LINE__);


    if ( $todec =~ m/^\{.*\}$/ )
	{
    }
	elsif( $todec =~ m/\[.*\]/)
	{
		MSwitch_LOG( $name, 6,"FOUND >");
	}
    else 
	{

        my $x = 0;
        while ( $todec =~ m/(.*)\{(.*)\}(.*)/ )
		{

            $x++;    # notausstieg
            last if $x > 20;    # notausstieg
            if ( defined $2 ) {
                my $part1 = $1;
                my $part2 = $2;
                my $part3 = $3;
                my $exec  = "my \$return = " . $part2 . ";return \$return;";
                $exec =~ s/#\[nl\]/\n/g;
                {
                    no warnings;
                    $part2 = eval $exec;
                }
                $todec = $part1 . $part2 . $part3;
            }
        }

    }

    my ( $sec, $min, $hour, $mday, $month, $year, $wday, $yday, $isdst ) =
      localtime( gettimeofday() );
    $month++;
    $year += 1900;
    $wday = 7 if $wday == 0;
	
	#my $mday2=$mday;
	#my $month2=$month;
	if ($mday<10){$mday="0".$mday;}
	if ($month<10){$month="0".$month;}
	
    my $hms = AnalyzeCommand( 0, '{return $hms}' );

    #$todec =~ s/\$ARG/TEST}/g;
	
	
	
	
	MSwitch_LOG( $name, 6,"todec3: > $todec".__LINE__);
	
	MSwitch_LOG( $name, 6,"timerarag: > ".($hash->{helper}{timerarag} // '')." ".__LINE__);
	MSwitch_LOG( $name, 6,"argbridge: > ".($hash->{helper}{argbridge} // '')." ".__LINE__);
	
	my $argvar = ($hash->{helper}{timerarag} // '') . ($hash->{helper}{argbridge} // '');
	
	$todec =~ s/\$ARG/$argvar/g;
    $todec =~ s/\$min/$min/g;
    $todec =~ s/\$hour/$hour/g;
    $todec =~ s/\$sec/$sec/g;
    $todec =~ s/\$month/$month/g;
    $todec =~ s/\$year/$year/g;
    $todec =~ s/\$day/$mday/g;
    $todec =~ s/\$wday/$wday/g;
    $todec =~ s/\$yday/$yday/g;
    $todec =~ s/\$hms/$hms/g;
	
	#$todec =~ s/\$day2/$mday2/g;
	#$todec =~ s/\$month2/$month2/g;
	
	
	MSwitch_LOG( $name, 6,"todec4: > $todec".__LINE__);
    return $todec;
}

################################################################

sub MSwitch_makefreecmdonly($$) {

    #ersetzungen und variablen für freecmd
    # nur für freecmdperl

    my ( $hash, $cs ) = @_;
    my $name = $hash->{NAME};

    if ( $cs =~ m/(.*)(\{)(.*)(\})/s ) {

        my $evtfull = $hash->{helper}{aktevent};
        my $event   = $hash->{helper}{aktevent};

        my @eventteile = split( /:/, $event, 3 );

        if ( !defined $eventteile[0] ) { $eventteile[0] = ""; }
        if ( !defined $eventteile[1] ) { $eventteile[1] = ""; }
        if ( !defined $eventteile[2] ) { $eventteile[2] = ""; }

        my $evtparts1 = $eventteile[0];
        my $evtparts2 = $eventteile[1];
        my $evtparts3 = $eventteile[2];

        my $firstpart = $1;
        ## variablendeklaration für perlcode / wird anfangs eingefügt
        my $newcode = "";
        if ( exists $hash->{helper}{evtparts}{device} ) {
            $newcode .=
              "my \$NAME = \"" . $hash->{helper}{evtparts}{device} . "\";";
        }
        else {
            $newcode .= "my \$NAME = \"\";";
        }

        $newcode .= "my \$SELF = \"" . $name . "\";\n";
        $newcode .= "my \$EVTPART1 = \"" . $evtparts1 . "\";\n";
        $newcode .= "my \$EVTPART2 = \"" . $evtparts2 . "\";\n";
        $newcode .= "my \$EVTPART3 = \"" . $evtparts3 . "\";\n";
        $newcode .= "my \$EVENT = \"" . $event . "\";\n";
        $newcode .= "my \$EVTFULL = \"" . $evtfull . "\";\n";
        $newcode .= $3;
        $cs = "{\n$newcode}";

        # entferne kommntarzeilen
        $cs =~ s/#\[SR\]/|/g;

        my $newcs = "";
        my @lines = split( /\n/, $cs );
        for my $lin (@lines) {
            $lin =~ s/^\s+//;
            $lin =~ s/(#)([^;]*)($)//g;
            $lin =~ s/^#.*//g;
            $newcs .= $lin . "\n";
        }
        $cs = $newcs;
        {
            no warnings;
            $cs = $firstpart . "" . eval($cs);
        }
        return $cs;
    }
    return $cs;
}

################################################################
sub MSwitch_makefreecmd($$) {

    #ersetzungen und variablen für freecmd
    # nur für freecmdperl

    my ( $hash, $cs ) = @_;
    my $name = $hash->{NAME};




#MSwitch_LOG( $name, 6,"FOUNDSTARTfreecmd > $cs");


my $newcode = "";
    if ( $cs =~ m/^(\{)(.*)(\})/s ) {
        my $oldpart = $2;
        

        my $event   = $hash->{helper}{aktevent};
		if (!defined $event ){$event ="";}
		my $evtfull = $event;

        my @eventteile = split( /:/, $event, 3 );

#next EVENT if @eventteile > 3;	# keine 4 stelligen events zulassen
#hier kann optiona eine zusammenfassung eingebaut werde ( zusammenfassung nach der 3 stelle

        if ( !defined $eventteile[0] ) { $eventteile[0] = ""; }
        if ( !defined $eventteile[1] ) { $eventteile[1] = ""; }
        if ( !defined $eventteile[2] ) { $eventteile[2] = ""; }

        my $evtparts1 = $eventteile[0];
        my $evtparts2 = $eventteile[1];
        my $evtparts3 = $eventteile[2];

        if ( exists $hash->{helper}{evtparts}{device} ) {
			
			if ( $cs !~ m/my \$NAME = \"\"/ ){
			
            $newcode .="my \$NAME = \"" . $hash->{helper}{evtparts}{device} . "\";\n";
			}
	  }
        else 
		{
			
			if ( $cs !~ m/my \$NAME = \"\"/ ){
			
            $newcode .= "my \$NAME = \"\";\n";
			}
        }
		
		
		
		
		
       if ( $cs !~ m/my \$SELF =/ ){ $newcode .= "my \$SELF = \"" . $name . "\";\n";}
	if ( $cs !~ m/my \$EVTPART1 =/ ){$newcode .= "my \$EVTPART1 = \"" . $evtparts1 . "\";\n";}
if ( $cs !~ m/my \$EVTPART2 =/ ){$newcode .= "my \$EVTPART2 = \"" . $evtparts2 . "\";\n";}
if ( $cs !~ m/my \$EVTPART3 =/ ){$newcode .= "my \$EVTPART3 = \"" . $evtparts3 . "\";\n";}
if ( $cs !~ m/my \$EVENT =/ ){$newcode .= "my \$EVENT = \"" . $event . "\";\n";}
        if ( $cs !~ m/my \$EVTFULL =/ ){$newcode .= "my \$EVTFULL = \"" . $evtfull . "\";\n";}
        $newcode .= $oldpart;
		
		
		
        $cs = "{\n$newcode}";

        # entferne kommntarzeilen
        $cs =~ s/#\[SR\]/[SR]/g;


#MSwitch_LOG( $name, 6,"FOUNDendefreecmd > $cs");



        my $newcs = "";
        my @lines = split( /\n/, $cs );
        for my $lin (@lines) {
            $lin =~ s/^\s+//;
            $lin =~ s/(#)([^;]*)($)//g;
            $lin =~ s/^#.*//g;
            $newcs .= $lin . "\n";
        }
        $cs = $newcs;
    }
    return $cs;

}
#################################
sub MSwitch_check_setmagic_i($$) {
    my ( $hash, $msg ) = @_;
    my $name = $hash->{NAME};
	my $incomming = $msg;
    # setmagic ersetzung

MSwitch_LOG( $name, 6, "-> SM Test $incomming  L:" . __LINE__ );


	$msg =~ s/\[Snippet:/[Snippet/g;

	my $org = $msg;

	my $x = 0;
	while ( $org =~ m/(\[([ari]:)?([a-zA-Z\d._]+):([a-zA-Z\d._\/-]+)(:(t|sec|i|[dr]\d?))?\])/ )
	{

#MSwitch_LOG( $name, 6, "-> SM Test LOOP $x  $org  L:" . __LINE__ );



	$x++;    # notausstieg notausstieg
    last if $x > 20;    # notausstieg notausstieg
	
	my $all = $1;
	my $praefix = $2;
	my $targdevice = $3;
	my $targreadname = $4;
	my $suffix = $5;
	my $zielhash = $defs{$3};
	my $val;

	 if(!$praefix || $praefix eq "r:") 
		{
		  my $r = $zielhash->{READINGS};
		  
		  if($suffix && ($suffix eq ":t" || $suffix eq ":sec")) 
		  {
			#return $all if (!$r || !$r->{$n});
			$val = $r->{$targreadname}{TIME};
			$val = int(gettimeofday()) - time_str2num($val) if($suffix eq ":sec");
		  }
		  else
		  {
		  $val = $r->{$targreadname}{VAL} ;
		  }
		}
	 
	$val = $hash->{$targreadname}  if (defined $praefix && $praefix eq "i:");
	$val = $attr{$targdevice}{$targreadname} if ((defined $praefix && $praefix eq "a:") && $attr{$targdevice});
		
	if($suffix && $suffix =~ /:d|:r|:i/ && $val =~ /(-?\d+(\.\d+)?)/) 
		{
		  $val = $1;
		  $val = int($val)                         if($suffix eq ":i" );
		  $val = round($val, defined($1) ? $1 : 1) if($suffix =~ /^:r(\d)?/);
		  $val = round($val, $1)                   if($suffix =~ /^:d(\d)/); #100753
		}
			
	$val ="undef" if ( !defined $val || $val eq "");
	
	
	$val =~ s/\$SELF/$name/g;
	$org =~s/(\[([ari]:)?([a-zA-Z\d._]+):([a-zA-Z\d._\/-]+)(:(t|sec|i|[dr]\d?))?\])/$val/;
	}


$org =~ s/\[Snippet/[Snippet:/g;

return $org;
}

#################################
sub MSwitch_setconfig($$) {
    my ( $hash, $aVal ) = @_;
    my $name = $hash->{NAME};

    my %keys;
    for my $attrdevice ( keys %{ $attr{$name} } )    #geht
    {
        delete $attr{$name}{$attrdevice};
    }
    my $testreading = $hash->{READINGS};
    my @areadings   = keys %$testreading;
    #
    for my $key (@areadings) {
        fhem("deletereading $name $key ");
    }
    my $Zeilen = '';
    open( BACKUPDATEI, "<./FHEM/MSwitch/$aVal" )
      || return "$name|no Backupfile ./MSwitch_Extensions/$aVal found\n";
    while (<BACKUPDATEI>) {
        $Zeilen .= $_;
    }
    close(BACKUPDATEI);
    $Zeilen =~ s/\n/#[EOL]/g;
    MSwitch_saveconf( $hash, $Zeilen );
    return;
}
#####################################
sub MSwitch_del_savedcmds($) {
    my ($hash) = @_;
    my $name = $hash->{NAME};
    my $savecmds =
      AttrVal( $name, 'MSwitch_DeleteCMDs', $deletesavedcmdsstandart );
    if (   exists $hash->{helper}{last_devicecmd_save}
        && $hash->{helper}{last_devicecmd_save} < ( time - $deletesavedcmds )
        && $savecmds ne "manually" )
    {
        delete $data{MSwitch}{devicecmds1};
        delete $data{MSwitch}{last_devicecmd_save};
    }
    return;
}
##################################
# Eventlog
sub MSwitch_Eventlog($$) {
    my ( $hash, $typ ) = @_;
    my $Name = $hash->{NAME};
    my $out1;
    my $seq;
    my $x   = 1;
    my $log = $hash->{helper}{eventlog};
    if ( $typ eq "clear" ) {
        delete $hash->{helper}{eventlog};
        delete $hash->{helper}{tmp};
        delete( $hash->{helper}{history} )
          ; # lösche historyberechnung verschieben auf nach abarbeitung conditions
            # sequenz
        return "ok, alle Daten gelöscht !";
    }

    if ( $typ eq "timeline" ) {
        $out1 =
"Eventlog - Timeline<br>---------------------------------------------------------------------------------------------------<br>";
        my $y = ( keys %{$log} ) - 1;
        for my $seq ( sort keys %$log ) {
            my $timestamp = FmtDateTime($seq);
            $out1 .=
"<input id =\"Checkbox-$x\"  name=\"Checkbox-$x\" type=\"checkbox\" value=\"test\" />";
            $out1 .=
                $timestamp . " "
              . $hash->{helper}{eventlog}{$seq}
              . " [EVENT/EVTPART1,2,3/EVTFULL:h$y]<br>";
            $hash->{helper}{tmp}{keys}{$x} = $seq;
            $x++;
            $y--;
        }
        $out1 .=
"<br><input type=\"button\" value=\"delete selected\" onclick=\" javascript: deletelog() \">";
        $out1 .=
          "<input type='hidden' id='dellog' name='dellog' size='5'  value ='"
          . $x . "'>";
    }

    if ( $typ eq "sequenzformated" ) {
        my $lastkey;
        my $firstkey;
        my $tmpseq;
        $out1 =
"Eventlog - sequenzeformated<br>---------------------------------------------------------------------------------------------------<br>";
        for $seq ( sort keys %$log ) {
            $firstkey = $seq if $x == 1;
            $lastkey = $seq;
            $out1   .= $hash->{helper}{eventlog}{$seq} . " ";
            $tmpseq .= $hash->{helper}{eventlog}{$seq} . " ";
            $x++;
        }
        chop($tmpseq);
        chop($out1);
        $out1 .=
"<br>---------------------------------------------------------------------------------------------------<br>";
        my $timeneed = int( $lastkey - $firstkey ) + 1;
        $out1 .= "Time needed for Sequenz = $timeneed Sekunden<br>&nbsp;<br>";
        $out1 .=
"<input name='edit' type='button' value='write sequenze to ATTR' onclick=' javascript: writeattr() '>";
        $out1 .=
"<br>&nbsp;<br>Folgende Attribute werden gesetzt und evtl. vorhandene Inhalte überschrieben:<br>MSwitch_Sequenz<br>MSwitch_Sequenz_time<br>Die Condition-Abfrage auf Match lautet:<br>[\$SELF:SEQUENCE_Number] eq '1'";
        $hash->{helper}{tmp}{sequenz}     = $tmpseq;
        $hash->{helper}{tmp}{sequenztime} = $timeneed;
    }
    $out1 = "Keine Daten vorhanden " if $x eq "1";
    return $out1;
}
#####################################
sub MSwitch_Writesequenz($) {
    my ($hash)   = @_;
    my $name     = $hash->{NAME};
    my $tmpseq   = $hash->{helper}{tmp}{sequenz};
    my $timeneed = $hash->{helper}{tmp}{sequenztime};
    delete $hash->{helper}{tmp};
    $attr{$name}{MSwitch_Sequenz}      = $tmpseq;
    $attr{$name}{MSwitch_Sequenz_time} = $timeneed;
    return;
}
#####################################
sub MSwitch_delete_singlelog($$) {
    my ( $hash, $arg ) = @_;
    my $Name = $hash->{NAME};
    $hash->{helper}{tmp}{deleted} = "on";
    chop($arg);
    my @args = split( /,/, $arg );
    for my $logs (@args) {
        my $todelete = $hash->{helper}{tmp}{keys}{$logs};
        delete $hash->{helper}{eventlog}{$todelete};
    }
    return $arg;
}
################################# MSwitch_Check_Event

sub MSwitch_makegroupcmd($$) {
    my ( $hash, $gruppe ) = @_;
    my $Name = $hash->{NAME};

    my @inhalt = split( /,/, $data{MSwitch}{$Name}{groups}{$gruppe} );

    # suche alle geräte
    my @alldevices    = ();
    my $anzahldevices = 0;    # anzahl der geräte
	
	    for my $dev (@inhalt) 
	{
		my @tmpdevices = devspec2array($dev);
        push( @alldevices, @tmpdevices );
	}
	
	
	
	my @finaldevices = ();
		
	for my $dev (@alldevices) 
		{
			if (defined($defs{$dev})) 
				{
				push( @finaldevices, $dev );
				}
			else
				{
				push( @finaldevices, "$dev - (Device not defined !)");		
				}
	
		}
	
	
    # foreach my $dev (@inhalt) 
	# {
		
		
		# if (defined($defs{$dev}))
		# {
        # my @tmpdevices = devspec2array($dev);
        # push( @alldevices, @tmpdevices );
		# }
		
      # # my @tmpdevices = devspec2array($dev);
      # # push( @alldevices, @tmpdevices );
	
    # }




    my @unfilter = ();
    for my $aktdevice (@finaldevices) {
        my $test = getAllSets($aktdevice);
        $anzahldevices++;
        my @cmdsatz = split( / /, $test );

        for my $aktsatz (@cmdsatz) {

            $data{MSwitch}{gruppentest}{$aktsatz} = 'ok';
            push( @unfilter, $aktsatz );
        }
    }

    my @testout = keys %{ $data{MSwitch}{gruppentest} };
    my @exitcmd = ();
    for my $allkeys (@testout) {
        next if $allkeys eq "";
        next if $allkeys eq " ";

        # escapen
        $allkeys =~ s/\[/\\\[/g;
        $allkeys =~ s/\{/\\\{/g;
        $allkeys =~ s/\./\\\./g;
        $allkeys =~ s/\$/\\\$/g;
        $allkeys =~ s/\*/\\\*/g;
        $allkeys =~ s/\+/\\\+/g;
        $allkeys =~ s/\(/\\\(/g;
        $allkeys =~ s/\)/\\\)/g;

        my $re       = qr/^$allkeys$/;
        my @gefischt = grep( /$re/, @unfilter );
        my $tmpanz   = @gefischt;
        if ( $tmpanz == $anzahldevices ) {
            push( @exitcmd, $allkeys );

        }
    }

    return join( ' ', @exitcmd );
}

#################################

sub MSwitch_makegroupcmdout($$) {
    my ( $hash, $gruppe ) = @_;
    my $Name = $hash->{NAME};
    my @inhalt = split( /,/, $data{MSwitch}{$Name}{groups}{$gruppe} );

    # suche alle geräte
    my @alldevices = ();
    for my $dev (@inhalt) 
	{
		my @tmpdevices = devspec2array($dev);
        push( @alldevices, @tmpdevices );
	}
		
	my @finaldevices = ();
		
	for my $dev (@alldevices) 
		{
			if (defined($defs{$dev})) 
				{
				push( @finaldevices, $dev );
				}
			else
				{
				push( @finaldevices, "$dev - (Device not defined !)");		
				}
	
		}
    my $outfile = join( '\n', @finaldevices );
    asyncOutput( $hash->{CL},
            "<html><center><br><textarea name=\"edit1\" id=\"edit1\"  rows=\""
          . "20\" cols=\"100\" STYLE=\"font-family:Arial;font-size:9pt;\">"
          . $outfile
          . "</textarea><br></html>" );
    return;
}

#################################

sub MSwitch_gettemplate($$) {
    my ( $hash, $template ) = @_;
    my $Name    = $hash->{NAME};
    my $tZeilen = "";
    my ( $err, $data );
    my $adress      = $templatefile . $template;
    my $localadress = "./FHEM/MSwitch/";

    if ( $template =~ m/\.*\/(.*)/s ) {
        $adress = $localadress . $1;
        open( BACKUPDATEI, "<$adress" )
          || MSwitch_LOG( "test", 1, "ERROR " . $adress );
        while (<BACKUPDATEI>) {
            $data .= $_;
        }
        close(BACKUPDATEI);
    }
    else {
        my $param = MSwitch_HttpParams($hash, $adress);
        ( $err, $data ) = HttpUtils_BlockingGet($param);
    }

    return "$data";
}

##########################################

sub MSwitch_loadnotify($$) {
    my ( $hash, $notify ) = @_;
    my $Name      = $hash->{NAME};
    my $nothash   = $defs{$notify};
    my $notinsert = $nothash->{DEF};
    $notinsert =~ s/\r//g;
    $notinsert =~ s/\t/    /g;
    return $notinsert;
}
##########################################
sub MSwitch_loadat($$) {
    my ( $hash, $at ) = @_;
    my $Name     = $hash->{NAME};
    my $athash   = $defs{$at};
    my $atdef    = $athash->{DEF};
    my $atcomand = $athash->{COMMAND};

    $atcomand =~ s/\r//g;
    $atcomand =~ s/\t/    /g;

    my $attimespec = $athash->{TIMESPEC};
    my $attrigtime = $athash->{TRIGGERTIME};

    my $string =
        $atdef
      . "[TRENNER]"
      . $atcomand
      . "[TRENNER]"
      . $attimespec
      . "[TRENNER]"
      . $attrigtime;

    return $string;
}
##########################################

sub MSwitch_notifyset($$) {
    my ( $hash, $arg1 ) = @_;
    my $Name   = $hash->{NAME};
    my $string = $arg1;

    if ( $string eq "all_events" ) {
        delete $hash->{NOTIFYDEV};
    }
    else {
        $hash->{NOTIFYDEV} = $string;
    }

    %ntfyHash = ();
    return $string;
}
##########################################
sub MSwitch_reloaddevices($$) {
    my ( $hash, $arg1 ) = @_;
    my $Name   = $hash->{NAME};
    my $string = '';
    my @devs;
    my @devscmd;
    my $aVal = $arg1;
    my @gset = split( /\[nl\]/, $aVal );
    for my $line (@gset) {
        my @lineset = split( /->/, $line );
        $lineset[0] =~ s/ //g;
        next if $lineset[0] eq "";
        push( @devs, $lineset[0] );
        $data{MSwitch}{$Name}{groups}{ $lineset[0] } = $lineset[1];
        $string = MSwitch_makegroupcmd( $hash, $lineset[0] );
        push( @devscmd, $string );
    }

    my $newnames = join( "[|]", @devs );
    my $newsets  = join( "[|]", @devscmd );
    $string = "$newnames" . "[TRENNER]" . "$newsets";
    return $string;
}

#########################################
sub MSwitch_reloadreadings($$) {
    my ( $hash, $arg1 ) = @_;
    my $Name = $hash->{NAME};
    #################
    my $devhash     = $defs{$arg1};           #name des devices
    my $testreading = $devhash->{READINGS};
    my @areadings =keys %$testreading;    # enthält alle readings des devices
    my $readings = join( "[|]", sort @areadings );
    #####################
    return $readings;
}

###############################################

sub MSwitch_whitelist($$) {
    my ( $hash, $arg1 ) = @_;
    my $Name = $hash->{NAME};
    $hash->{NOTIFYDEV} = $arg1;
    %ntfyHash = ();
    return;
}

###############################################

sub MSwitch_savetemplate($$$) {
    my ( $hash, $arg1, $arg2 ) = @_;
    my $Name = $hash->{NAME};
    $hash->{NOTIFYDEV} = $arg1;
    if ( -d "FHEM/MSwitch" ) {

    }
    else {
        mkdir( "FHEM/MSwitch", 0777 );
    }

    $arg2 =~ s/\[EOL\]/\n/g;
    $arg2 =~ s/\[SP\]/ /g;
    $arg2 =~ s/\[RA\]/#/g;
    $arg2 =~ s/\[PL\]/+/g;
    $arg2 =~ s/\[AN\]/"/g;
    $arg2 =~ s/\[SE\]/;/g;
    $arg2 =~ s/\[AND\]/&/g;

    open( BACKUPDATEI, ">FHEM/MSwitch/$arg1.txt" )
      ;    # Datei zum Schreiben öffnen
    print BACKUPDATEI "$arg2\n";
    close(BACKUPDATEI);

    asyncOutput( $hash->{CL},
"<html><center><br>Das Template wurde unter \"./FHEM/MSwitch/$arg1.txt gespeichert\"<br></html>"
    );

    return;
}

##############################################
sub MSwitch_PerformHttpRequest($$) {
    my ( $hash, $def ) = @_;
    my $name        = $hash->{NAME};
    my $showevents  = AttrVal( $name, "MSwitch_generate_Events", 0 );
    my $maxreadings = AttrVal( $name, "MSwitch_ExtraktHTTP_max", '1000' );
    if ( AttrVal( $name, 'MSwitch_Debug', '0' ) ne "0" ) { $showevents = 1 }
    my $data;
    my $err = "";
    fhem("deletereading $name FullHTTPResponse");
    my $param = MSwitch_HttpParams($hash, $def);

#HttpUtils_NonblockingGet($param);  	# Starten der HTTP Abfrage. Es gibt keinen Return-Code.

    ( $err, $data ) = HttpUtils_BlockingGet($param);
    if (
        length($err) >
        1 )    # wenn ein Fehler bei der HTTP Abfrage aufgetreten ist
    {
        MSwitch_LOG $name, 1, "$err";
		
		$showevents = MSwitch_checkselectedevent( $hash, "FullHTTPResponse" );
        readingsSingleUpdate( $hash, "FullHTTPResponse", $err, $showevents );
        return;

    }
    $data{MSwitch}{$name}{HTTPresponse} = $data;

    my $mapss = AttrVal( $name, "MSwitch_ExtraktHTTPMapping", "no_mapping" );
    my @maps;
    @maps = split( /\n/, $mapss );
    my $regex =
      AttrVal( $name, "MSwitch_ExtraktfromHTTP", "FullHTTPResponse->(.*)" );
    my @gset = split( /\n/, $regex );

    readingsBeginUpdate($hash);

    for my $line (@gset) {
        my @lineset    = split( /->/, $line );
        my $reading    = $lineset[0];
        my $reg        = $lineset[1];
        my $regex      = qr/$reg/;
        my $regexblank = $reg;

        fhem( "deletereading $name $reading" . "_.*" );

        if ( my @matches = $data =~ /$regex/sg ) {
            my $arg = join( "#[trenner]", @matches );

            # mapping
            if ( $mapss ne "no_mapping" ) {
                for my $mapping (@maps) {
                    my @mapset = split( /->/, $mapping );
                    my $org    = $mapset[0];
                    my $ers    = $mapset[1];

                    if ( defined $ers ) {
                        $arg =~ s/$org/$ers/g;
                    }
                    else {
						$ers ="";
                        $arg =~ s/$org/$ers/g;
                    }
                }
            }

            my @newmatch = split( /#\[trenner\]/, $arg );
            $arg = join( ",", @newmatch );
            my $x = 0;
            if ( @newmatch > 1 && $reading ne "FullHTTPResponse" ) {
                for my $match (@newmatch) {
                    last if $x > $maxreadings;
                    readingsBulkUpdate( $hash, $reading . "_" . $x, $match,1 );
                    $x++;
                }
            }

            if ( $reading eq "FullHTTPResponse" ) {
                $arg =
                    "for more details \"get $name HTTPresponse\"    ..... "
                  . substr( $arg, 0, 150 )
                  . " .....";
            }
            readingsBulkUpdate( $hash, $reading, $arg,1 );
        }
        else {
            MSwitch_LOG $name, 5, "no match found for regex $reg";
            readingsBulkUpdate( $hash, $reading, "no match" ,1);
        }
    }
    readingsEndUpdate( $hash, $showevents );
    return;
}

##############################################
sub MSwitch_PerformGetRequest($$) {
    my ( $hash, $data ) = @_;
    my $name = $hash->{NAME};

    my $showevents  = AttrVal( $name, "MSwitch_generate_Events", 0 );
    my $maxreadings = AttrVal( $name, "MSwitch_ExtraktHTTP_max", '1000' );
    if ( AttrVal( $name, 'MSwitch_Debug', '0' ) ne "0" ) { $showevents = 1 }
    $data{MSwitch}{$name}{HTTPresponse} = $data;
    my $mapss = AttrVal( $name, "MSwitch_ExtraktHTTPMapping", "no_mapping" );
    my @maps;
    @maps = split( /\n/, $mapss );
    my $regex =
      AttrVal( $name, "MSwitch_ExtraktfromHTTP", "FullGETResponse->(.*)" );
    my @gset = split( /\n/, $regex );

    readingsBeginUpdate($hash);

    for my $line (@gset) {
        my @lineset    = split( /->/, $line );
        my $reading    = $lineset[0];
        my $reg        = $lineset[1];
        my $regex      = qr/$reg/;
        my $regexblank = $reg;

        fhem( "deletereading $name $reading" . "_.*" );

        if ( my @matches = $data =~ /$regex/sg ) {
            my $arg = join( "#[trenner]", @matches );

            # mapping
            if ( $mapss ne "no_mapping" ) {
                for my $mapping (@maps) {
                    my @mapset = split( /->/, $mapping );
                    my $org    = $mapset[0];
                    my $ers    = $mapset[1];
                    $arg =~ s/$org/$ers/g if ( defined $ers );
                }
            }

            my @newmatch = split( /#\[trenner\]/, $arg );
            $arg = join( ",", @newmatch );
            my $x = 0;
            if ( @newmatch > 1 && $reading ne "FullGETResponse" ) {
                for my $match (@newmatch) {
                    last if $x > $maxreadings;
                    readingsBulkUpdate( $hash, $reading . "_" . $x, $match );
                    $x++;
                }
            }

            if ( $reading eq "FullGETResponse" ) {
                $arg =
                    "for more details \"get $name HTTPresponse\"    ..... "
                  . substr( $arg, 0, 150 )
                  . " .....";
            }
            readingsBulkUpdate( $hash, $reading, $arg );
        }
        else {
            MSwitch_LOG $name, 5, "no match found for regex $reg";
            readingsBulkUpdate( $hash, $reading, "no match" );
        }
    }
    readingsEndUpdate( $hash, $showevents );
    return;
}

###########################################################

sub X_ParseHttpResponse($) {
    my ( $param, $err, $data ) = @_;
    my $hash = $param->{hash};
    my $name = $hash->{NAME};
my $showevents = MSwitch_checkselectedevent( $hash, "fullResponse" );
    if ( $err ne "" )    # wenn ein Fehler bei der HTTP Abfrage aufgetreten ist
    {
        MSwitch_LOG $name, 1,
            "error while requesting "
          . $param->{url}
          . " - $err";    # Eintrag fürs Log
		

        readingsSingleUpdate( $hash, "fullResponse", "ERROR", 0 )
          ;               # Readings erzeugen
    }
    elsif ( $data ne ""
      ) # wenn die Abfrage erfolgreich war ($data enthält die Ergebnisdaten des HTTP Aufrufes)
    {
        Log3( $name, 1,
          "url " . $param->{url} . " returned: $data" );    # Eintrag fürs Log
            # An dieser Stelle die Antwort parsen / verarbeiten mit $data
        readingsSingleUpdate( $hash, "fullResponse", $data, 0 )
          ;    # Readings erzeugen
    }
}

#######################

sub MSwitch_Countdown_new(@) {
	
	return;
    my ($countdevice) = @_;
    my ( $name, $oldtime ) = split( /\|/, $countdevice );
    my $hash     = $defs{$name};
    my $jump     = AttrVal( $name, "MSwitch_Delay_Count", 10 );
    my $fulltime = 0;
                MSwitch_LOG( $name, 6, "->------------ COUNTDOWN L:");

    readingsBeginUpdate($hash);
    for my $countdown ( keys %{ $hash->{helper}{countdown} } ) {
		
	MSwitch_LOG( $name, 6, "->------------ COUNTDOWN $countdown L:");

		
		
		my $showevents = MSwitch_checkselectedevent( $hash, $countdown );
	
        $hash->{helper}{countdown}{$countdown} =
          $hash->{helper}{countdown}{$countdown} - $jump;
        if ( $hash->{helper}{countdown}{$countdown} <= 0 ) {
            delete $hash->{helper}{countdown}{$countdown};
            my $format =
              AttrVal( $name, 'MSwitch_Format_Lastdelay', "HH:MM:SS" );
            $format =~ s/HH/00/g;
            $format =~ s/MM/00/g;
            $format =~ s/SS/00/g;
            $format =~ s/ss/0/g;
            readingsBulkUpdate( $hash, $countdown, $format,1 );
            next;
        }

        my $sek      = $hash->{helper}{countdown}{$countdown};
        my $h        = int( $sek / 3600 );
        my $rest     = $sek % 3600;
        my $min      = int( $rest / 60 );
        my $sekunden = $rest % 60;
        $h        = sprintf( "%2.2d", $h );
        $min      = sprintf( "%2.2d", $min );
        $sekunden = sprintf( "%2.2d", $sekunden );
        my $format = AttrVal( $name, 'MSwitch_Format_Lastdelay', "HH:MM:SS" );
        $format =~ s/HH/$h/g;
        $format =~ s/MM/$min/g;
        $format =~ s/SS/$sekunden/g;
        $format =~ s/ss/$sek/g;
        readingsBulkUpdate( $hash, $countdown, $format ,1);
        my $fulltimeincomming = $fulltime;
        $fulltime = $fulltime + $hash->{helper}{countdown}{$countdown};
    }

    readingsEndUpdate( $hash, 1 );

    if ( $fulltime > 0 ) {
        $hash->{helper}{countdownstatus} = "aktiv";
        # starte neuen timer nach $jump sekunden
        my $istzeit  = gettimeofday();
        my $diff     = $istzeit - $oldtime;
        my $timecond = $istzeit + $jump;
        if ( $diff > 0 ) { $timecond = $timecond - $diff; }
        $hash->{helper}{countdownnexttime} = $timecond;
        my $msg = "$name|$timecond";
        InternalTimer( $timecond, "MSwitch_Countdown_new", $msg );
    }
    else {
        $hash->{helper}{countdownstatus} = "inaktiv";
        delete $hash->{helper}{countdownnexttime};
    }
    return;
}

#######################
#######################
#######################
sub HILFSROUTINEN() { }
#######################
#######################
#######################

sub timetoseconds(@) {
    my ( $name, $string ) = @_;
    return if $string eq "";
    my $x = 0;
    while ( $string =~ m/(.*?)(\d{2}:\d{2}:\d{2})(.*)/ ) {
        $x++;    # notausstieg notausstieg
        last if $x > 20;    # notausstieg notausstieg
        my $firstpart = $1;
        my $lastpart  = $3;
        my $middle    = $2;
        my $hdel      = ( substr( $middle, 0, 2 ) ) * 3600;
        my $mdel      = ( substr( $middle, 3, 2 ) ) * 60;
        my $sdel      = ( substr( $middle, 6, 2 ) ) * 1;
        my $code      = $hdel + $mdel + $sdel;
        $string = $firstpart . $code . $lastpart;
    }
    return $string;
}
 
#######################

sub MSwitch_Get_Devices(@) {
    my ( $hash, ) = @_;
    my @found_devices = devspec2array("TYPE=.*");
    my $arg = join( ",", @found_devices );
    return $arg;
}

########################

sub MSwitch_checkselectedevent($$) {
my ( $hash, $tocheck ) = @_;
return 1 if $tocheck eq "state";
my $name     = $hash->{NAME};
my $showevents = AttrVal( $name, "MSwitch_generate_Events", 0 );
return 1 if $showevents == 1;


if ( exists  $hash->{helper}{selectedevents}{$tocheck} ){
$showevents = $hash->{helper}{selectedevents}{$tocheck} == 1? 1:0 ;

}
return $showevents ;
}

########################

sub MSwitch_assoziation($) {
	my ( $hash ) = @_;
	my $Name     			= $hash->{NAME};
	my $trigger 			= ReadingsVal( $Name, '.Trigger_device', 'undef' );
	my $triggercond = MSwitch_Load_Tcond($hash);
	my $triggerwhitelist 	= ReadingsVal( $Name, '.Trigger_Whitelist', 'undef' );
	my @affecteddevices =  MSwitch_Load_Details($hash);
	my $conditions;
	my $assos;
	MSwitch_LOG( $Name, 6, "--- Execute sub MSwitch_assoziation --- L:" . __LINE__ );

	if ($triggercond ne "undef")
	{
		$conditions.=$triggercond;
	}
	
	if ($trigger eq "all_events")
	{
		if ($triggerwhitelist ne "undef")
		{
			my @found_devices = devspec2array($triggerwhitelist);
			$assos.= "@found_devices"." ";
		}
		else
		{
			my @found_devices = devspec2array("NAME=.*");
			$assos.= "@found_devices"." ";
		}
	}
	else
	{
		$assos.=$trigger." ";
	}
	
	for (@affecteddevices) 
	{
        my @devicesplit = split( /#\[NF\]/, $_ );
		my @affectedname = split( /-/,$devicesplit[0] );
		
		my $cond1 = $devicesplit[9];
        my $cond2 = $devicesplit[10];
		
		if ($cond1 ne "undef" && $cond1 ne "")
		{
			$conditions.=$cond1;
		}
		
		if ($cond2 ne "undef" && $cond2 ne "")
		{
			$conditions.=$cond2;
		}
		
		if ($affectedname[0] ne "FreeCmd")
			{
				$assos.=$affectedname[0]." ";
				next;
			}

		if ($affectedname[0] eq "FreeCmd")
			{
				my $summary = $devicesplit[1] . " " . $devicesplit[3];
				$summary .= " ".$devicesplit[3] . " " . $devicesplit[4];
				$summary =~ s/\$SELF/$Name/g;
				my $x = 0;
				while ( $summary =~ m/(.*)(set#\[sp\])(.*?)(#\[sp\])(.*)/ ) 
				{
					$x++;
					last if $x > 10;
					$assos.=$3." ";
					$summary = $1." CHANGED ".$5;
				}
			}
	}

	if ($conditions ne "")
	{
		$conditions =~ s/#\[dp\]/:/g;
		$conditions =~ s/#\[sp\]/ /g;
		my $y = 0;
				while ( $conditions =~ m/(\[([ari]:)?([a-zA-Z\d._]+):([a-zA-Z\d._\/-]+)(:(t|sec|i|[dr]\d?))?\])/ ) 
				{
					$y++;
					last if $y > 10;
					$assos.=$3." ";
					$conditions =~ s/$3:$4/CHANGED/g;
				}
	}
	delete $hash->{DEF};
	$assos =~ s/$Name //g;
	chop($assos);
	my @arrayassos = split( / /,$assos );
	my %saw;
	my @out = grep(! $saw{$_}++, @arrayassos);  
	readingsSingleUpdate( $hash, ".associatedWith", "@out", 0 );
	return;
	}
######################################################

sub MSwitch_Set_deletefiles($@)
{
my ( $hash, $name, $cmd, $arg1 ) = @_;
my @entris = split (/,/,$arg1);
my $pfad =  AttrVal( 'global', 'backupdir', $restoredirn ) ;
$pfad.="/MSwitch/";
opendir(DIR, $pfad);
for (@entris){
my $delete = $pfad.'/'.$_;
unlink($delete);
	}
closedir(DIR);
return;
}

######################################################
sub MSwitch_Set_extractbackup($@) {
	my ( $hash, $name, $cmd, $arg1 ) = @_;

    my $string  = $arg1;
    my $Zeilen  = "";
    my @devicenames;
	my $pfad =  AttrVal( 'global', 'backupdir', $restoredirn ) ;
	$pfad.="/MSwitch/";

    open( BACKUPDATEI, "<" . $pfad . $string )
      || return "no Backupfile found!\n";

    while (<BACKUPDATEI>) {
        $Zeilen .= $_;
    }
    close(BACKUPDATEI);
	
	$Zeilen=MSwitch_Asc($Zeilen);
	
	my @found = split( /\n/, $Zeilen );
	my $names;
	for (@found) {
        if ( $_ =~ m/#N -> (.*)/ )    # setreading
        {
            $Zeilen = $1;
            $Zeilen =~ s/#\[nl\]/\n/g;
            $names.= $Zeilen." ";
        }
    }
	return "$names";
}

######################################################
sub MSwitch_Set_extractbackup1($@) {
	my ( $hash, $name, $cmd, $arg1 ,$arg2 ) = @_;
    my $string  = $arg1;
	my $Zeilen  = "";
    my @devicenames;
	my $pfad =  AttrVal( 'global', 'backupdir', $restoredirn ) ;
	$pfad.="/MSwitch/";
    open( BACKUPDATEI, "<" . $pfad . $string )
      || return "no Backupfile found!\n";

    while (<BACKUPDATEI>) {
        $Zeilen.= $_;
    }
	($Zeilen) =~ s/([a-fA-F0-9]{2})?/chr(hex $1)/eg;
	my @found = split( /\n/, $Zeilen );
	my $found =0;
	my $result ="";
	
	for (@found) 
	{
        if ( $_ =~ m/#N -> $arg2/ )    # setreading
        {
			$result.= "#T -> Einzelrestore"."\n";
			$result.= "#N -> $arg2"."\n";
			$found =1;
			next;
        }
		elsif  ( $_ =~ m/#N -> (.*)/ )
		{
			$found = 0;
		}
		next if ($found ==0);
		$result.= $_."\n";
    }
	
	($result) =~ s/(.|\n)/sprintf("%02lx ", ord $1)/eg;
    $result =~ s/ //g;
	return "$result";
}

######################################################
sub MSwitch_Hex($) {
	my ($savedetaills) = @_;
	($savedetaills) =~ s/(.|\n)/sprintf("%02lx", ord $1)/eg;
	return $savedetaills;
	
}
 
######################################################
sub MSwitch_Asc($) {
	my ($org)=@_;
	
	 if ( $org =~ m/[G-Zg-z]/ ) {
		 return $org; 
	 }
	
	my (@test) = $org =~ m/(\w{2})/g;
    my $savedetails ="";
	#my $Name = "test";
    for (@test) {
        $savedetails  .=  chr( hex $_ );
    }
	
	$savedetails =~ s/#\[se\]/;/g;
	$savedetails =~ s/#\[ti\]/~/g;
	$savedetails =~ s/#\[dp\]/:/g;
	
	
	$savedetails =~ s/#\[EK1\]/(/g;
	$savedetails =~ s/#\[EK2\]/)/g;
	$savedetails =~ s/#\[pr\]/%/g;

	return $savedetails;
}

######################################################
sub MSwitch_Save_Details($$) {
my ($hash,$savedetails)=@_;
readingsSingleUpdate( $hash, ".Device_Affected_Details_new", MSwitch_Hex($savedetails), 1 );
return;
}
######################################################
sub MSwitch_Load_Details($) {
my ($hash)=@_;
my $Name     			= $hash->{NAME};
my $test = ReadingsVal( $Name, '.Device_Affected_Details_new', 'no_device' );

return if $test eq "no_device";

if (exists $data{MSwitch}{$Name}{Device_Affected_Details} )
	{
		my $data = $data{MSwitch}{$Name}{Device_Affected_Details};
		my @testidsdev = split( /#\[ND\]/, $data );
		return @testidsdev ;
	}
else 
	{
	my $data = 	MSwitch_Asc($test);
	$data{MSwitch}{$Name}{Device_Affected_Details}=$data;
	my @testidsdev = split( /#\[ND\]/, $data  );
	
	
	return @testidsdev;
	}
return;
}
######################################################
sub MSwitch_Load_Tcond($) {
my ($hash)=@_;
my $Name = $hash->{NAME};
my $data;

	if (exists $data{MSwitch}{$Name}{TCond} )
	{
		 $data = $data{MSwitch}{$Name}{TCond};
		return $data ;
	}
else 
	{
	my $test = ReadingsVal( $Name, '.Trigger_condition', '' );
	 $data = 	MSwitch_Asc($test);
	$data{MSwitch}{$Name}{TCond}=$data;
	return $data ;
	}
return $data;
}
####################################################




# Shared implementation helpers

sub MSwitch_DeleteRepeats {
    my ($hashref) = @_;
    my $inhalt = $hashref->{helper}{repeats};
    for my $a ( sort keys %$inhalt ) {
        my $key = $hashref->{helper}{repeats}{$a};
        RemoveInternalTimer($key);
    }
    delete $hashref->{helper}{repeats};
    return;
}

sub MSwitch_LoadDistributor {
    my ($hash, $name) = @_;
    my $bridge = ReadingsVal( $name, '.Distributor', 'undef' );
    if ( $bridge ne "undef" ) {
        my @test = split( /\n/, $bridge );
        for my $testdevices (@test) {
            my ( $key, $val ) = split( /=>/, $testdevices );
            $hash->{helper}{eventtoid}{$key} = $val;
        }
    }
    return;
}

sub MSwitch_HttpParams {
    my ($hash, $url) = @_;
    return {
        url      => "$url",
        timeout  => 5,
        hash     => $hash,
        method   => "GET",
        header   => "User-Agent: None\r\nAccept: application/json",
        callback => \&X_ParseHttpResponse
    };
}

1;