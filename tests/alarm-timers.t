use strict;
use warnings;
use Test::More;
use FindBin;
use vars qw(%defs %attr %data %modules %intAt $FW_ME %FW_webArgs $FW_RETTYPE $FW_RET);
my (@cmds, @deleted, @cancelled);
sub Log3($$$) {}
sub Log($$) {}
sub AttrVal($$$) {my ($n,$a,$default)=@_; return $attr{$n}{$a}//$default}
# Model the static HH:MM and HH:MM:SS branches of FHEM GetTimeSpec.
# No dynamic expression evaluation or real FHEM event/timer dispatch.
sub GetTimeSpec($) {
    my ($s) = @_;
    return (undef,$1,$2,$3) if $s =~ /^([0-9]+):([0-5][0-9]):([0-5][0-9])$/;
    return (undef,$1,$2,0) if $s =~ /^([0-9]+):([0-5][0-9])$/;
    return ("Wrong timespec",undef,undef,undef);
}
sub fhem {push @cmds,$_[0]; return undef}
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
for my $case (['0:05',300],['1:30',5400],['0:00:10',10],['1:02:03',3723],['0:00',undef],['0:00:99',undef]) {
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
done_testing();
