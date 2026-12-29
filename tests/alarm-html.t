use strict;
use warnings;
use Test::More;
use FindBin;
use JSON;
use vars qw(%defs %attr %data %modules %intAt $FW_ME %FW_webArgs $FW_RETTYPE $FW_RET);

# Checks that the alarm page shows stored values unchanged. FHEM is stubbed.
my @log;
sub Log3($$$) {push @log,$_[2]}
sub Log($$) {}
sub AttrVal($$$) {my ($n,$a,$default)=@_; return $attr{$n}{$a}//$default}
sub IsIgnored {0}
sub TimeNow {'now'}
sub CommandCancel {}
sub CommandDelete {}
sub CommandDefine {}
sub CommandAttr {my ($n,$a,$v)=split(' ',$_[1],3); $attr{$n}{$a}=$v; return undef}
sub fhem {}
sub toJSON {JSON->new->canonical->encode($_[0])}
sub readingsSingleUpdate {$_[0]{READINGS}{$_[1]}{VAL}=$_[2]}
# copy of 01_FHEMWEB.pm (fhem-mirror, 2026-12-28): " is not escaped
sub FW_htmlEscape($) {
    my ($txt)=@_;
    $txt=~s/&/&amp;/g; $txt=~s/</&lt;/g; $txt=~s/>/&gt;/g; $txt=~s/'/&apos;/g;
    return $txt;
}
my $file="$FindBin::Bin/../FHEM/95_Alarm.pm";
defined(do $file) or die $@ || $!;
$FW_ME='/fhem';
Alarm_Initialize({});

# what a browser reads from a value attribute
sub shown {
    my ($html)=@_;
    my %char=(quot=>'"',apos=>"'",lt=>'<',gt=>'>',amp=>'&');
    $html=~s/&(quot|apos|lt|gt|amp);/$char{$1}/g;
    return $html;
}
my $special=q({"a" ne 'b' && 1+1 > 1 ? sprintf("%02d",1) : "50%25 #<b>&amp;";$x});
my $al='AlarmTest';
$defs{$al}={NAME=>$al,NR=>1,DATA=>{armstate=>{map {("level$_"=>'armed')} 0..7}},
    READINGS=>{lockstate=>{VAL=>'unlocked'},short=>{VAL=>''},map {("level$_"=>{VAL=>'armed'})} 0..7}};
my %field=(armwait=>'armwait',armact=>'armaction',disarmact=>'disarmaction',cancelact=>'cancelaction',armdelay=>'armdelay',
    level3cond=>'l3c',level3start=>'l3s',level3end=>'l3e',level3autocan=>'l3o',level3msg=>'l3m');
$attr{$al}{$_}=$special for keys %field;
my %settings=(
    Sensor=>["alarm0,","Sensor:(on\\|off) \\d",$special,'disarm'],
    Actor=>["alarm0,","trigger X a\\|b \\n $special",$special,'0:00'],
    NoUnset=>["alarm0,","set X a\\|b",'','0:00'],
);
for my $d (keys %settings) {
    $defs{$d}={NAME=>$d,NR=>2,TYPE=>'dummy'};
    $attr{$d}={alarmDevice=>$d eq 'Sensor' ? 'Sensor' : 'Actor',alarmSettings=>join('|',@{$settings{$d}})};
}
my $html=Alarm_Html($al);
for my $name (sort keys %field) {
    my ($value)=$html=~/ id="$field{$name}"[^>]*? value="([^"]*)"\/>/;
    is(shown($value//''),$special,"$name is shown unchanged");
}
for my $d (sort keys %settings) {
    my ($row)=$html=~/<tr[^>]*>(?:(?!<tr).)*?<td id="$d"(.*?)<\/tr>/s;
    my @value=map {shown($_)} $row=~/<input type="text"[^>]*? value="([^"]*)"\/>/g;
    my @want=@{$settings{$d}}[1..($d eq 'Sensor' ? 2 : 3)];
    is_deeply(\@value,\@want,"$d is shown unchanged");
}
# FHEMWEB replaces the content of elements with the informId of a device by its state
unlike($html,qr/ informId="$_"/,"$_ row is not replaced by the device state")
    foreach( sort keys %settings );
like($html,qr/<option value="disarm" selected="selected">/,'sensor type follows an escaped pipe');
ok(!(grep {/Settings incomplete/} @log),'escaped pipes do not make settings incomplete');

# the page shows escapes, but the commands are still executed without them
is_deeply([Alarm_getsettings($defs{$al},'NoUnset','Actor')],['alarm0,','set X a|b','','0:00'],'actor commands are unescaped');
$attr{NoUnset}{alarmSettings}='alarm0,|set X a%7Cb \\$SHORT|0:05';
is_deeply([Alarm_getsettings($defs{$al},'NoUnset','Actor')],['alarm0,','set X a|b $SHORT','','0:05'],'legacy %7C and missing unset command');

delete $attr{$al}{$_} for keys %field;
$html=Alarm_Html($al);
for my $name (qw(armwait armact disarmact cancelact level3msg)) {
    like($html,qr/ id="$field{$name}"[^>]*? value=""\/>/,"$name without attribute is shown empty");
}
# alarm.js compares the fields with these values
my $stored='</script>"\\ 1';
$attr{$al}{armact}=$stored;
$attr{Sensor}{alarmSettings}='alarm0,|a\|b|"x"|on';
($html)=Alarm_Html($al)=~/^var alarmstored = (.*);$/m;
unlike($html,qr/</,'stored values cannot end the script');
$html=decode_json($html);
is($html->{$al}{armact},$stored,'stored attribute');
is_deeply($html->{Sensor},{alarmSettings=>$attr{Sensor}{alarmSettings}},'stored sensor settings, nothing else');
ok(!exists $html->{$al}{armwait},'missing attribute is missing');
done_testing();
