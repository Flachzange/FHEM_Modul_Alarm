use strict;
use warnings;
use Test::More;
use FindBin;
use Scalar::Util qw(refaddr);
use vars qw(%defs %attr %data %modules %intAt $FW_ME %FW_webArgs $FW_RETTYPE $FW_RET);

# Checks that all outputs follow the global attribute language. FHEM is stubbed.
my (@cmds,@events);
sub Log3($$$) {}
sub Log($$) {}
sub AttrVal($$$) {my ($n,$a,$default)=@_; return $attr{$n}{$a}//$default}
sub IsIgnored {0}
sub TimeNow {'now'}
sub CommandCancel {push @cmds,"cancel $_[1]"}
sub CommandDelete {}
sub fhem {push @cmds,$_[0]; return undef}
sub toJSON {'{}'}
sub FW_htmlEscape($) {$_[0]}
sub readingsBeginUpdate {}
sub readingsEndUpdate {}
sub readingsBulkUpdate {push @events,$_[1]; $_[0]{READINGS}{$_[1]}{VAL}=$_[2]}
sub readingsSingleUpdate {push @events,$_[1]; $_[0]{READINGS}{$_[1]}{VAL}=$_[2]}
$FW_ME='/fhem';

my $file="$FindBin::Bin/../FHEM/95_Alarm.pm";
open(my $fh,'<',$file) or die $!;
my $source=do {local $/; <$fh>};
$source=~s/^\x{EF}\x{BB}\x{BF}//;
$source=~s/^__END__.*//ms;
sub load {
    my ($code)=@_;
    local $SIG{__WARN__}=sub {warn @_ unless $_[0]=~/^Subroutine \w+ redefined/};
    eval "$code;1" or die $@;
    delete $data{FWEXT};
    Alarm_Initialize({});
}
sub language {
    my ($lang)=@_;
    defined $lang ? ($attr{global}{language}=$lang) : delete $attr{global}{language};
}
sub button {Alarm_Html('AlarmTest')=~/<input type="button" value="([^"]*)" onclick="javascript:alarm_set\(/ ? $1 : undef}
sub menu {$data{FWEXT}{Alarmx}{NAME}}
$attr{AlarmTest}={statedisplay=>'simple',level0autocan=>'0:10'};
$attr{Sensor}{alarmSettings}='alarm0,|event|message|on';
sub armed {
    $defs{AlarmTest}={NAME=>'AlarmTest',NR=>1,DATA=>{armstate=>{map {("level$_"=>'armed')} 0..7}},
        READINGS=>{lockstate=>{VAL=>'unlocked'},short=>{VAL=>''},map {("level$_"=>{VAL=>'armed'})} 0..7}};
}
armed();

# start in German, as after a restart
language('DE');
load($source);
is(menu(),'Alarmanlage','menu entry after loading in German');
is(button(),'Parameter setzen','page after loading in German');

for my $case ([undef,'EN'],['EN','EN'],['DE','DE'],['EN','EN'],['DE','DE'],[undef,'EN'],['DE','DE'],['FR','EN'],['de','EN'],['','EN']) {
    my ($lang,$effective)=@$case;
    my $label=defined $lang ? "language '$lang'" : 'language not set';
    language($lang);
    is(button(),$effective eq 'DE' ? 'Parameter setzen' : 'Set Parameters',"$label: page");
    is(menu(),$effective eq 'DE' ? 'Alarmanlage' : 'Alarm System',"$label: menu entry");
}

# the active table is reused until the effective language changes
language(undef);
my $table=Alarm_SetLanguage();
for my $lang ('EN','FR',undef) {
    language($lang);
    is(refaddr(Alarm_SetLanguage()),refaddr($table),'table is reused for '.($lang//'no language'));
}
# it is a copy, the translations themselves stay unchanged
my %english=%$table;
$_='changed' for values %$table;
language('DE');
my %german=%{Alarm_SetLanguage()};
is($german{arm},"Sch\x{C3}\x{A4}rfen",'German text is unchanged');
language('EN');
is_deeply(Alarm_SetLanguage(),\%english,'English texts are unchanged');
is_deeply([sort keys %german],[sort keys %english],'both languages have the same keys');

# a deleted menu entry is not created again
delete $data{FWEXT}{Alarmx};
language('DE');
Alarm_SetLanguage();
ok(!exists $data{FWEXT}{Alarmx},'deleted menu entry stays deleted');

# messages and AutoCancel
sub run {@cmds=@events=(); Alarm_Exec('AlarmTest',0,@_)}
my %text=(EN=>['AutoCancel','canceled by:'],DE=>['AutoWiderruf','widerrufen durch:']);
my %seen;
for my $lang (qw(EN DE)) {
    armed();
    language($lang eq 'EN' ? 'DE' : 'EN');
    Alarm_SetLanguage();
    language($lang);
    run('Sensor','event','on');
    my ($timer)=grep {/^sleep/} @cmds;
    is($timer,"sleep 600 alarm0.autocancel quiet;{Alarm_Exec('AlarmTest',0,'$text{$lang}[0]','dummy','off')}","$lang: AutoCancel command");
    push @{$seen{raise}},"@events";
    # changing the language does nothing to the raised alarm
    @cmds=@events=();
    language($lang eq 'EN' ? 'DE' : 'EN');
    Alarm_SetLanguage();
    is_deeply([@cmds,@events],[],"$lang: language change triggers nothing");
    is($defs{AlarmTest}{READINGS}{level0}{VAL},'Sensor',"$lang: alarm stays raised");
    language($lang);
    run($text{$lang}[0],'dummy','off');
    is($defs{AlarmTest}{READINGS}{state}{VAL},"OOOOOOOO $text{$lang}[1] $text{$lang}[0]","$lang: cancellation message");
    is_deeply([grep {/^cancel/} @cmds],['cancel alarm0.autocancel quiet','cancel alarm0actions quiet'],"$lang: timers are canceled");
    push @{$seen{cancel}},"@events";
}
is($seen{$_}[0],$seen{$_}[1],"$_: same reading updates in both languages") for qw(raise cancel);

# a missing German text is shown in English
(my $incomplete=$source)=~s/^\s*"setparms"\s*=>\s*"Parameter setzen",\n//m or die 'German text not found';
language('DE');
load($incomplete);
is(button(),'Set Parameters','missing German text is shown in English');
is(menu(),'Alarmanlage','other texts stay German');
done_testing();
