use strict;
use warnings;
use Test::More;
use FindBin;
use vars qw(%defs %attr %data %modules %intAt $FW_ME %FW_webArgs $FW_RETTYPE $FW_RET);

# Loads a complete configuration and checks that its behavior survives an
# update as well as opening and saving the alarm page. FHEM itself is stubbed.
my (@cmds, %notify);
sub Log3($$$) {}
sub Log($$) {}
sub AttrVal($$$) {my ($n,$a,$default)=@_; return $attr{$n}{$a}//$default}
sub IsIgnored {0}
sub IsDisabled {0}
sub TimeNow {'now'}
sub toJSON {'{}'}
sub FileWrite {undef}
sub FW_htmlEscape($) {return $_[0]}
sub fhem {push @cmds,$_[0]; return undef}
sub CommandCancel {}
sub CommandDelete {}
sub CommandDefine {my ($n,$t,$re)=split(' ',$_[1],4); $notify{$n}=$re; return undef}
sub CommandAttr {my ($n,$a,$v)=split(' ',$_[1],3); $attr{$n}{$a}=$v; return undef}
sub readingsBeginUpdate {}
sub readingsEndUpdate {}
sub readingsBulkUpdate {$_[0]{READINGS}{$_[1]}{VAL}=$_[2]}
sub readingsSingleUpdate {$_[0]{READINGS}{$_[1]}{VAL}=$_[2]}
my $file="$FindBin::Bin/../FHEM/95_Alarm.pm";
defined(do $file) or die $@ || $!;
$FW_ME='/fhem';
Alarm_Initialize({});

open(my $fh,'<',"$FindBin::Bin/fixtures/alarm-config.cfg") or die $!;
while (my $line=<$fh>) {
    chomp $line;
    $line=~s/;;/;/g;
    if ($line=~/^define (\S+) (\S+)/) {$defs{$1}={NAME=>$1,TYPE=>$2,NR=>scalar keys %defs}}
    elsif ($line=~/^attr (\S+) (\S+) (.*)$/) {$attr{$1}{$2}=$3}
}
close($fh);
my $al='AlarmTest';
my @actors=grep {AttrVal($_,'alarmDevice','') eq 'Actor'} sort keys %defs;
my @sensors=grep {AttrVal($_,'alarmDevice','') eq 'Sensor'} sort keys %defs;

sub state_all {
    my ($state)=@_;
    my $h=$defs{$al};
    $h->{DATA}{armstate}={map {("level$_"=>$state)} 0..7};
    $h->{READINGS}={lockstate=>{VAL=>'unlocked'},short=>{VAL=>''},map {("level$_"=>{VAL=>$state})} 0..7};
    @cmds=();
}

# everything the module does with this configuration, as text
sub behavior {
    my @result;
    state_all('disarmed');
    %notify=();
    Alarm_CreateNotifiers($al);
    push @result,"$_ ".join('|',sort split(/\|/,$notify{$_})) for sort keys %notify;
    push @result,map {"level$_ on=".AttrVal($al,"level${_}onact",'').' off='.AttrVal($al,"level${_}offact",'')} 0..7;
    for my $level (0..7) {
        state_all('disarmed');
        Alarm_Arm($al,$level,'x','event','arm');
        push @result,"arm $level: $_" for @cmds;
        my ($s)=grep {my ($l,undef,undef,$act)=split(/\|/,$attr{$_}{alarmSettings}); $act eq 'on' && $l=~/alarm$level/} @sensors;
        state_all('armed');
        local @{$attr{$al}}{"level${level}start","level${level}end"}=('0:00','23:59');
        Alarm_Exec($al,$level,$s,'event','on');
        push @result,"raise $level: by ".$defs{$al}{READINGS}{"level$level"}{VAL};
        push @result,"raise $level: $_" for @cmds;
        @cmds=();
        Alarm_Exec($al,$level,'x','event','cancel');
        push @result,"cancel $level: $_" for @cmds;
    }
    return \@result;
}

my %stored=map {("$_"=>$attr{$al}{$_})} grep {/^level[0-7]o(?:n|ff)act$/} keys %{$attr{$al}};
is(scalar(keys %stored),16,'fixture contains generated actions');
my $before=behavior();
is($attr{$al}{$_},$stored{$_},"$_ is regenerated unchanged") for sort keys %stored;
ok((grep {/^arm 5: sleep 800 alarm5\.arm\.dly /} @$before),'armdelay 13:20 is 800 seconds');
my %autocan=(0=>1500,2=>600,3=>45,4=>43200,6=>4500);
for my $level (0..7) {
    my @timer=grep {/^raise $level: sleep (\d+) alarm$level\.autocancel /} @$before;
    is(scalar @timer,exists $autocan{$level} ? 1 : 0,"level $level AutoCancel timer");
    like($timer[0],qr/sleep $autocan{$level} /,"level $level AutoCancel after $autocan{$level} seconds") if exists $autocan{$level};
}

for my $level (0..7) {
    ok((grep {/^raise $level: by Sensor_/} @$before),"level $level is raised");
}
for my $sensor (@sensors) {
    my ($levels,$regexp,undef,$act)=split(/\|/,$attr{$sensor}{alarmSettings});
    is_deeply([grep {index($notify{"alarm$_.$act.N"}//'',"($regexp)")>=0} 0..7],[$levels=~/(\d)/g],"$sensor is notified for its levels only");
}

my %settings=map {($_=>$attr{$_}{alarmSettings})} @actors;
my $html=Alarm_Html($al);
is_deeply({map {($_=>$attr{$_}{alarmSettings})} @actors},\%settings,'opening the page keeps all actor settings');

# store the displayed time fields, as "Set Parameters" does
my %shown=(armdelay=>'00:13:20',level0autocan=>'00:25:00',level1autocan=>'0:00',level2autocan=>'00:10:00',
           level3autocan=>'00:00:45',level4autocan=>'12:00:00',level5autocan=>'0:00',level6autocan=>'01:15:00',level7autocan=>'90');
for my $name (sort keys %shown) {
    my $id=$name=~/^level(\d)/ ? "l$1o" : $name;
    my ($value)=$html=~/id="$id"[^>]* value="([^"]*)"/;
    is($value,$shown{$name},"$name is shown as $shown{$name}");
    $attr{$al}{$name}=$value;
}
my @delay=$html=~/name="delay"[^>]* value="([^"]*)"/g;
is_deeply(\@delay,['0:00','00:00:07','00:12:34','01:02:03','00:10:00','00:00:45','00:10:00','00:02:05','00:00:03','1:3x'],'displayed actor delays');
$attr{$_}{alarmSettings}=~s/[^|]*\z/shift @delay/e for @actors;
is_deeply(behavior(),$before,'behavior is identical after saving the page');
done_testing();
