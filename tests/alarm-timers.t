use strict;
use warnings;
use Test::More;
use FindBin;
use vars qw(%defs %attr %data %modules %intAt $FW_ME %FW_webArgs $FW_RETTYPE $FW_RET);
my (@cmds, @deleted, @cancelled, @defined, @attrcmds, @log);
sub Log3($$$) {push @log,$_[2]}
sub Log($$) {}
sub AttrVal($$$) {my ($n,$a,$default)=@_; return $attr{$n}{$a}//$default}
sub fhem {push @cmds,$_[0]; return undef}
sub FW_htmlEscape($) {return $_[0]}
sub CommandDefine {push @defined,$_[1]; my ($n,$t,$def)=split(' ',$_[1],3); $defs{$n}={NAME=>$n,TYPE=>$t,DEF=>$def}; return undef}
sub CommandAttr {my ($n,$a,$v)=split(' ',$_[1],3); push @attrcmds,"$n $a"; $attr{$n}{$a}=$v; return undef}
sub IsIgnored {0}
my %disabled;
sub IsDisabled {$disabled{$_[0]} // 0}
sub TimeNow {'now'}
sub toJSON {'{}'}
sub FileWrite {undef}
sub CommandCancel {push @cancelled,$_[1]}
sub CommandDelete {push @deleted,$_[1]; delete $defs{$_[1]}}
sub readingsBeginUpdate {}
sub readingsEndUpdate {}
sub readingsBulkUpdate {$_[0]{READINGS}{$_[1]}{VAL}=$_[2]}
sub readingsSingleUpdate {$_[0]{READINGS}{$_[1]}{VAL}=$_[2]}
my $file="$FindBin::Bin/../FHEM/95_Alarm.pm";
my $loaded=do $file;
die $@ || $! unless defined $loaded;
Alarm_Initialize({});
$attr{AlarmTest}{statedisplay}='simple';
$attr{Sensor}{alarmSettings}='alarm0|event|test message|0';
for my $case (['0:05',300],['1:30',5400],['0:00:10',10],['1:02:03',3723],['0:00',undef],['00:00',undef],['0:00:00',undef],['{"0:00:".(5+5)}',10],['24:00',86400],['0:00:99',undef],['90',undef],['1',undef],['x',undef],['{die}',undef]) {
    my ($dur,$seconds)=@$case;
    my $h=$defs{AlarmTest}={NAME=>'AlarmTest',DATA=>{armstate=>{level0=>'armed'}},READINGS=>{short=>{VAL=>''},map {("level$_"=>{VAL=>$_==0?'armed':'disarmed'})} 0..7}};
    $attr{AlarmTest}{level0autocan}=$dur;
    @cmds=();
    Alarm_Exec('AlarmTest',0,'Sensor','event','on');
    my @timer=grep {/^sleep /} @cmds;
    if (defined $seconds) {
        is(scalar @timer,1,"$dur schedules timer");
        like($timer[0],qr/^sleep $seconds alarm0\.autocancel quiet;/,"$dur -> $seconds seconds");
    } else {is(scalar @timer,0,"$dur schedules no timer")}
    is($h->{READINGS}{level0}{VAL},'Sensor',"$dur does not prevent alarm");
}
for my $action (qw(cancel disarm off)) {
    $defs{AlarmTest}{READINGS}{level0}{VAL}='Sensor';
    $defs{$_}={TYPE=>'at'} for qw(alarm0dly1 alarm0dly22 alarm0.autocancel alarm1dly1 alarm10dly1 alarm0dlyXYZ);
    $defs{alarm0dly7}={TYPE=>'dummy'};
    (@deleted,@cancelled)=();
    Alarm_Exec('AlarmTest',0,'Sensor','event',$action);
    is_deeply([sort @deleted],[sort qw(alarm0dly1 alarm0dly22 alarm0.autocancel)],"$action deletes only matching legacy at devices");
    is_deeply([sort @cancelled],[sort 'alarm0.autocancel quiet','alarm0actions quiet'],"$action still cancels both sleep IDs");
}

sub setup {
    my ($state)=@_;
    (%defs,%attr)=();
    $defs{AlarmTest}={NAME=>'AlarmTest',DATA=>{armstate=>{map {("level$_"=>$state)} 0..7}},
      READINGS=>{lockstate=>{VAL=>'unlocked'},short=>{VAL=>''},map {("level$_"=>{VAL=>$state})} 0..7}};
    $attr{AlarmTest}={statedisplay=>'simple',map {("level${_}start"=>'0:00',"level${_}end"=>'23:59')} 0..7};
    (@cmds,@defined,@attrcmds,@log)=();
}

# armdelay: number = expected delay, 0 = armed immediately, undef = not armed
for my $case ([undef,0],['0',0],['0:00',0],['00:00',0],['00:00:00',0],
              ['1:30',90],['0:30',30],['12:30',750],['00:01:30',90],['00:00:30',30],['01:00:00',3600],
              ['90',undef],['0:90',undef],['0:5',undef],['1:30x',undef],["1:30\n",undef],['x',undef]) {
    my ($val,$seconds)=@$case;
    my $label='armdelay '.($val // 'unset'); $label=~s/\n/\\n/;
    setup('disarmed');
    $attr{AlarmTest}{armdelay}=$val if defined $val;
    Alarm_Arm('AlarmTest',2,'Sensor','event','arm');
    my @timer=grep {/^sleep /} @cmds;
    my $h=$defs{AlarmTest};
    if (!defined $seconds) {
        is($h->{READINGS}{level2}{VAL},'disarmed',"$label does not arm");
        is($h->{DATA}{armstate}{level2},'disarmed',"$label keeps arm state");
        is(scalar @timer,0,"$label schedules nothing");
        ok((grep {/cannot be armed/} @log),"$label is logged");
    } elsif ($seconds==0) {
        is($h->{READINGS}{level2}{VAL},'armed',"$label arms immediately");
        is(scalar @timer,0,"$label schedules nothing");
    } else {
        is($h->{READINGS}{level2}{VAL},'armwait',"$label waits");
        like($timer[0],qr/^sleep $seconds alarm2\.arm\.dly quiet;/,"$label -> $seconds seconds");
        $attr{AlarmTest}{armdelay}='x';
        Alarm_Arm('AlarmTest',2,'Sensor','delay','arm');
        is($h->{READINGS}{level2}{VAL},'armed',"$label: pending arming completes after attribute change");
    }
    is($h->{READINGS}{level1}{VAL},'disarmed',"$label leaves other levels alone");
}

# actor delay: number = expected delay, 0 = immediately, undef = actor ignored
sub actors {
    my (%delay)=@_;
    setup('armed');
    $defs{$_}={NAME=>$_,TYPE=>'dummy'} for ('S','C',keys %delay);
    $attr{S}={alarmDevice=>'Sensor',alarmSettings=>'alarm0,|S:on|m|on'};
    $attr{C}={alarmDevice=>'Sensor',alarmSettings=>'alarm0,|C:off|m|off'};
    $attr{$_}={alarmDevice=>'Actor',alarmSettings=>"alarm0,|set $_ on|set $_ off|$delay{$_}"} for keys %delay;
    my %before=map {($_=>$attr{$_}{alarmSettings})} keys %delay;
    Alarm_CreateNotifiers('AlarmTest');
    is($attr{$_}{alarmSettings},$before{$_},"delay '$delay{$_}' is not rewritten") for sort keys %delay;
    ok(!(grep {!/^AlarmTest level|^alarm0\./} @attrcmds),'only generated attributes are written');
    return ($attr{AlarmTest}{level0onact},$attr{AlarmTest}{level0offact});
}
for my $case (['0:00',0],['00:00',0],['00:00:00',0],['0',0],['',0],
              ['0:30',30],['1:30',90],['10:00',600],['20:00',1200],['12:30',750],
              ['00:00:30',30],['00:01:30',90],['00:10:00',600],['01:00:00',3600],['1:00:30',3630],
              ['30',30],['600',600],['3600',3600],
              ['0:90',undef],['1:30x',undef],['x',undef]) {
    my ($val,$seconds)=@$case;
    my ($on,$off)=actors(Act=>$val);
    if (!defined $seconds) {
        unlike($on.$off,qr/set Act/,"delay '$val' ignores the actor");
        ok((grep {/Wrong delay time.*Act/} @log),"delay '$val' is logged");
    } elsif ($seconds==0) {
        is($on,'set Act on;',"delay '$val' acts immediately");
    } else {
        is($on,"cancel alarm0actions quiet;sleep $seconds alarm0actions quiet;set Act on;","delay '$val' -> $seconds seconds");
        is($off,'cancel alarm0actions quiet;set Act off;',"delay '$val' is canceled");
    }
}
is((actors(A=>'x',B=>'0:00',D=>'10:00'))[0],
   'cancel alarm0actions quiet;set B on;sleep 600 alarm0actions quiet;set D on;','an invalid actor does not affect the others');

# rendering the page reads actor settings repeatedly and must not modify them
for my $settings ('alarm0,|set Act a\|b|set Act off|30','alarm0,|set Act on|set Act off|x','alarm0,|set Act on|0:30') {
    setup('disarmed');
    $attr{Act}={alarmDevice=>'Actor',alarmSettings=>$settings};
    Alarm_getsettings($defs{AlarmTest},'Act','Actor') for 1..2;
    is($attr{Act}{alarmSettings},$settings,"reading '$settings' keeps it");
    is(scalar @attrcmds,0,'no attribute is written');
}

# the page shows hh:mm:ss with the meaning of the field and writes nothing
sub page {
    my ($armdelay,$autocan,$delay)=@_;
    setup('disarmed');
    $defs{AlarmTest}{NR}=1;
    $attr{AlarmTest}{armdelay}=$armdelay if defined $armdelay;
    $attr{AlarmTest}{level0autocan}=$autocan if defined $autocan;
    $defs{Act}={NAME=>'Act',TYPE=>'dummy'};
    $attr{Act}={alarmDevice=>'Actor',alarmSettings=>"alarm0,|set Act on|set Act off|$delay"};
    my $html=Alarm_Html('AlarmTest');
    is(scalar(@attrcmds)+scalar(@cmds),0,'opening the page writes no attribute');
    return map {$html=~/$_[^>]* value="([^"]*)"/ ? $1 : 'missing'} 'id="armdelay"','id="l0o"','name="delay"';
}
$FW_ME='/fhem';
for my $case ([['1:30','1:30','1:30'],['00:01:30','01:30:00','00:01:30']],
              [['12:30','0:05','600'],['00:12:30','00:05:00','00:10:00']],
              [['00:01:30','00:00:30','01:00:00'],['00:01:30','00:00:30','01:00:00']],
              [[undef,undef,'0:00'],['0:00','0:00','0:00']],
              [['00:00:00','00:00','0'],['0:00','0:00','0:00']],
              [['90','{timer()}','x'],['90','{timer()}','x']],
              [['99:59','23:59','90:00'],['01:39:59','23:59:00','01:30:00']]) {
    my ($in,$out)=@$case;
    my @shown=page(@$in);
    is_deeply(\@shown,$out,'page shows '.join(' ',@$out));
    is_deeply([page(@shown)],$out,'saving and opening again keeps '.join(' ',@$out));
}
# escaped pipes in sensor settings, for all four sensor types (#7)
sub notifiers {
    my %sensor=(Off=>'alarm0,|Off:on||off',@_);
    setup('disarmed');
    $defs{$_}={NAME=>$_,TYPE=>'dummy'} for keys %sensor;
    $attr{$_}={alarmDevice=>'Sensor',alarmSettings=>$sensor{$_}} for keys %sensor;
    Alarm_CreateNotifiers('AlarmTest');
    return {map {/^alarm(\d\.\w+)\.N notify (\S+) / ? ($1=>$2) : ("invalid: $_"=>1)} @defined};
}
is_deeply(notifiers(Off=>'alarm0,|Off:(x\|y)|a\|b|off',On=>'alarm0,|On:(x\|y)|a\|b|on',
                    Arm=>'alarm0,|Arm:(x\|y)|a\|b|arm',Disarm=>'alarm0,|Disarm:(x\|y)|a\|b|disarm'),
          {'0.off'=>'(Off:(x|y))','0.on'=>'(On:(x|y))','0.arm'=>'(Arm:(x|y))','0.disarm'=>'(Disarm:(x|y))'},
          'escaped pipes work for all sensor types');
ok(!(grep {/incomplete/} @log),'escaped pipes do not make settings incomplete');
is_deeply(notifiers(On=>'alarm0,|On:v\d+\.x|Text|on',On2=>'alarm0,|On2:y|Text|on'),
          {'0.off'=>'(Off:on)','0.on'=>'(On:v\d+\.x)|(On2:y)'},'other escapes of raising sensors stay unchanged');
is_deeply(notifiers(On=>'alarm0,|On:(temp a\|temp b)|Text|on',On2=>'alarm0,|On2:y|Text|on'),
          {'0.off'=>'(Off:on)','0.on'=>'(On:(temp\sa|temp\sb))|(On2:y)'},'spaces do not break the notify of the level');
is_deeply(notifiers(On=>'alarm0,|On:(x|y)|Text|on',On2=>'alarm0,|On2:y|Text|on'),
          {'0.off'=>'(Off:on)','0.on'=>'(On2:y)'},'a sensor with an unescaped pipe is still ignored');
ok((grep {/incomplete for alarmSensor On$/} @log),'and logged');
# escapes of canceling sensors, same regexp as for raising sensors (#11)
for my $case (['v\d+','v\d+'],['v1\.5','v1\.5'],['\(a\)','\(a\)'],['(a\|b\d)','(a|b\d)'],
              ['a b','a\sb'],['a\ b','a\sb'],['a\sb','a\sb'],
              ['(x\|y)','(x|y)'],['v.*:[a-f]{3}','v.*:[a-f]{3}']) {
    my ($stored,$regexp)=@$case;
    is_deeply(notifiers(Off=>"alarm0,|S:$stored|a\\|b|off",On=>"alarm0,|S:$stored|a\\|b|on"),
              {'0.off'=>"(S:$regexp)",'0.on'=>"(S:$regexp)"},"regexp $stored cancels and raises");
}
is_deeply(notifiers(Off=>'alarm0,|S:a%7Cb||off'),{'0.off'=>'(S:a|b)'},'%7C of a canceling sensor is still a pipe');

# a second run changes only what is different
my @sensors=(Off=>'alarm0,|Off:on||off',On=>'alarm0,|On:on||on',Arm=>'alarm0,|Arm:on||arm',Disarm=>'alarm0,|Disarm:on||disarm');
notifiers(@sensors);
$defs{Actor}={NAME=>'Actor',TYPE=>'dummy'};
$attr{Actor}={alarmDevice=>'Actor',alarmSettings=>'alarm0,|set X on|set X off|0:00'};
sub again {(@defined,@deleted,@attrcmds)=(); Alarm_CreateNotifiers('AlarmTest'); return [[sort @deleted],[sort map {(split ' ')[0]} @defined]]}
is_deeply(again(),[[],[]],'an added actor does not touch the notifiers');
is_deeply(\@attrcmds,['AlarmTest level0onact','AlarmTest level0offact'],'only the action lists are written');
again();
is_deeply(\@attrcmds,[],'nothing is written without a change');
$attr{On}{alarmSettings}='alarm0,|On:off||on';
is_deeply(again(),[['alarm0.on.N'],['alarm0.on.N']],'only the changed notifier is created again');
$disabled{'alarm0.off.N'}=1;
is_deeply(again(),[['alarm0.off.N'],['alarm0.off.N']],'a disabled notifier is created again');
%disabled=();
delete $attr{Arm};
is_deeply(again(),[['alarm0.arm.N'],[]],'a notifier without sensor is deleted');
$attr{AlarmTest}{level0start}='x';
is_deeply(again(),[[map {"alarm0.$_.N"} qw(disarm off on)],[]],'a level with an invalid start loses all notifiers');

# actions and message without attribute, as after clearing the fields (#8)
for my $case ([undef,'m'],['text','m text'],['0','m 0']) {
    my ($msg,$short)=@$case;
    setup('armed');
    $attr{S}={alarmDevice=>'Sensor',alarmSettings=>'alarm0,|S:on|m|on'};
    $attr{AlarmTest}{level0msg}=$msg if defined $msg;
    Alarm_Exec('AlarmTest',0,'S','on','on');
    is($defs{AlarmTest}{READINGS}{short}{VAL},$short,'message '.($msg // 'unset')." -> '$short'");
}
for my $delay ('0:00','0:30') {
    setup('disarmed');
    $attr{AlarmTest}{armdelay}=$delay;
    Alarm_Arm('AlarmTest',0,'S','on','arm');
    is_deeply([grep {$_ ne '' && !/^sleep /} @cmds],[],"armdelay $delay: no command without armwait and armact");
}

done_testing();
