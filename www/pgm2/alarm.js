//########################################################################################
// alarm.js
// Version 5.01
// See 95_Alarm for licensing
//########################################################################################
//# Original author: Prof. Dr. Peter A. Henning (pah)
//# Maintainer: Flachzange

//------------------------------------------------------------------------------------------------------
// Determine csrfToken
//------------------------------------------------------------------------------------------------------

var req = new XMLHttpRequest();
req.open('GET', document.location.href, false);
req.send(null);
var csrfToken = req.getResponseHeader('X-FHEM-csrfToken');
if( csrfToken == null ){
    csrfToken = "null";
}

//------------------------------------------------------------------------------------------------------
// Animated Icon
//------------------------------------------------------------------------------------------------------

var bellfill;

function blinkbell() {
    var w = document.getElementById("alarmicon");
    if (w) {
        if (bellfill == alarmcolor) {
            bellfill = "white";
            w.getElementsByClassName("alarmst_b")[0].setAttribute("fill", "white");
            w.getElementsByClassName("alarmst_sb")[0].setAttribute("fill", "white");
        } else {
            bellfill = alarmcolor;
            w.getElementsByClassName("alarmst_b")[0].setAttribute("fill", alarmcolor);
            w.getElementsByClassName("alarmst_sb")[0].setAttribute("fill", alarmcolor);
        }
    }
}

function updateIcon(name, alarmst) {
    var w = document.getElementById(name);
    if (w) {
        switch (alarmst) {
            case "disarmed":
            w.getElementsByClassName("alarmst_b")[0].setAttribute("fill", "white");
            w.getElementsByClassName("alarmst_sb")[0].setAttribute("fill", "white");
            if (blinking == 1) {
                clearInterval(blinker);
                blinking = 0;
            }
            break;
            
            case "mixed":
            w.getElementsByClassName("alarmst_b")[0].setAttribute("fill", armwaitcolor);
            w.getElementsByClassName("alarmst_sb")[0].setAttribute("fill", "white");
            if (blinking == 1) {
                clearInterval(blinker);
                blinking = 0;
            }
            break;
            
            case "armed":
            w.getElementsByClassName("alarmst_b")[0].setAttribute("fill", armcolor);
            w.getElementsByClassName("alarmst_sb")[0].setAttribute("fill", "white");
            if (blinking == 1) {
                clearInterval(blinker);
                blinking = 0;
            }
            break;
            
            default:
            if (blinking == 0) {
                blinker = setInterval('blinkbell()', 250);
                blinking = 1;
            }
        }
    }
}

$("body").on('DOMSubtreeModified', "#hid_levels", function () {
    var w = document.getElementById("hid_levels");
    var v = document.getElementById("alarmicon");
    var t = v.getElementsByClassName("arec");
    var ifnd;
    var sfnd;
    var col;
    for (i = 0; i < alarmno; i++) {
        var s = w.getElementsByClassName("hid_lx")[i].innerHTML;
        if (ast[i] != s) {
            switch (s) {
                case "disarmed":
                col = disarmcolor;
                break;
                case "armwait":
                col = armwaitcolor;
                break;
                case "armed":
                col = armcolor;
                break;
                default:
                col = alarmcolor
            }
            t[i].setAttribute("fill", col);
            ast[i] = s;
            ifnd = i;
            sfnd = s;
        }
    }
    if (ifnd && (iconmap.includes(ifnd))) {
        var aan = true;
        var adn = true;
        var aln = "";
        var atn = "";
        for (i = 0; i < alarmno; i++) {
            if (iconmap.includes(i)) {
                var s = ast[i];
                if (s != "disarmed" && s != "armwait" && s != "armed") {
                    aln = aln + i + ",";
                    atn = atn + s + ",";
                } else {
                    adn = adn && ((s == "disarmed") ||(s == "armwait"));
                    aan = aan && (s == "armed");
                }
            }
        }
        
        if (adn != ad || aan != aa || aln != al) {
            aa = aan;
            ad = adn;
            al = aln;
            at = atn;
            
            var iconstate;
            if (al != "") {
                iconstate = al;
            } else {
                if (aa && (! ad)) {
                    iconstate = "armed";
                } else {
                    if ((! aa) && ad) {
                        iconstate = "disarmed";
                    } else {
                        iconstate = "mixed";
                    }
                }
            }
            updateIcon('alarmicon', iconstate);
        }
    }
});

//------------------------------------------------------------------------------------------------------
// Write the Attribute Value
//------------------------------------------------------------------------------------------------------

function alarm_setAttribute(name, attr, val) {
    //set Alarm Attribute
    var location = document.location.pathname;
    if (location.substr(location.length -1, 1) == '/') {
        location = location.substr(0, location.length -1);
    }
    var url = document.location.protocol + "//" + document.location.host + location;
    FW_cmd(url + '?XHR=1&fwcsrf=' + csrfToken + '&cmd.' + name + '=attr%20' + name + '%20' + encodeURIComponent(attr) + '%20' + encodeURIComponent(val));
}

function alarm_cancel(name, level) {
    var val;
    var nam;
    
    var location = document.location.pathname;
    if (location.substr(location.length -1, 1) == '/') {
        location = location.substr(0, location.length -1);
    }
    var url = document.location.protocol + "//" + document.location.host + location;
    
    FW_cmd(url + '?XHR=1&fwcsrf=' + csrfToken + '&cmd.' + name + '={Alarm_Exec("' + name + '",' + level + ',"web","button","off")}');
}

function alarm_arm(name, level) {
    var val;
    var nam;
    var command = document.getElementById('l' + level + 'x').checked;
    if (command == true) {
        command = "arm";
    } else {
        command = "disarm";
    }
    var location = document.location.pathname;
    if (location.substr(location.length -1, 1) == '/') {
        location = location.substr(0, location.length -1);
    }
    var url = document.location.protocol + "//" + document.location.host + location;
    
    FW_cmd(url + '?XHR=1&fwcsrf=' + csrfToken + '&cmd.' + name + '={Alarm_Arm("' + name + '",' + level + ',"web","button","' + command + '")}');
}

function alarm_testaction(name, dev, type) {
    var cmd;
    var nam;
    if (type == 'set') {
        cmd = document.getElementById(dev).parentElement.children[2].children[0].value;
    } else {
        cmd = document.getElementById(dev).parentElement.children[3].children[0].value;
    }
    var cmds;
    cmds = cmd.replace(/\\/g, '\\');
    cmds = cmds.replace(/\'/g, '\"');
    cmds = cmds.replace(/\$/g, '\\$');
    alert(cmds);
    
    var location = document.location.pathname;
    if (location.substr(location.length -1, 1) == '/') {
        location = location.substr(0, location.length -1);
    }
    var url = document.location.protocol + "//" + document.location.host + location;
    
    FW_cmd(url + '?XHR=1&fwcsrf=' + csrfToken + '&cmd.' + name + '={Alarm_Test("' + name + '","' + cmds + '")}');
}


// button is missing if the page comes from an older 95_Alarm.pm
function alarm_set(name, button) {
    var val;
    var nam;
    
    var location = document.location.pathname;
    if (location.substr(location.length -1, 1) == '/') {
        location = location.substr(0, location.length -1);
    }
    var url = document.location.protocol + "//" + document.location.host + location;
    
    // the green tick stays until the next input and is shown only if FHEM reported no error
    var tick = button ? button.nextElementSibling : { style: {} };
    var edited = false;
    document.addEventListener('input', function () {
        edited = true;
        tick.style.visibility = 'hidden';
    }, { once: true });
    function setButton(busy, ok) {
        if (button) {
            button.disabled = busy;
        }
        tick.style.visibility = ok && !edited ? 'visible' : 'hidden';
    }
    setButton(true, false);

    var open = 0;
    var timer;
    var warned = false;
    var failed = false;
    // every change triggers events in FHEM: send only values that differ from the stored ones
    // alarmstored is missing if the page comes from an older 95_Alarm.pm
    function save(dev, attr, val) {
        var stored = typeof alarmstored == 'undefined' ? null : alarmstored[dev] || (alarmstored[dev] = {});
        if (stored && (stored[attr] || '') === val) {
            return;
        }
        open++;
        FW_cmd(url + '?XHR=1&fwcsrf=' + csrfToken + '&cmd.' + dev + '=' + (val ? 'attr' : 'deleteattr') + '%20' + dev + '%20' + attr + (val ? '%20' + encodeURIComponent(val) : ''), function (ret) {
            clearTimeout(timer);
            if (ret.trim()) {
                failed = true;
                FW_errmsg(ret, 5000);
            } else if (stored) {
                stored[attr] = val;
            }
            if (--open > 0) {
                timer = setTimeout(notSaved, 10000);
                return;
            }
            createNotifiers();
        });
    }
    // only after FHEM has answered all other requests
    function createNotifiers() {
        timer = setTimeout(notSaved, 10000);
        FW_cmd(url + '?XHR=1&fwcsrf=' + csrfToken + '&cmd.' + name + ' ={main::Alarm_CreateNotifiers("' + name + '")}', function (ret) {
            clearTimeout(timer);
            var created = ret.trim() == 'Created alarm notifiers';
            if (!created) {
                FW_errmsg(ret, 5000);
            } else if (warned) {
                FW_errmsg("");
            }
            setButton(false, created && !failed);
        });
    }
    function notSaved() {
        warned = true;
        setButton(false, false);
        FW_errmsg("Alarm: settings not completely saved, FHEM does not answer. The alarm still uses the previous actions. Please save again.");
    }
    timer = setTimeout(notSaved, 10000);

    // FHEM rejects an attribute without a value: an empty field saves its default, or deletes the attribute
    function saveField(attr, id, preset) {
        var val = document.getElementById(id).value;
        if (!val.trim()) {
            val = preset || '';
        }
        save(name, attr, val);
    }

    // saving arm data
    saveField('armdelay', 'armdelay', '0:00');
    saveField('armwait', 'armwait');
    saveField('armact', 'armaction');
    saveField('disarmact', 'disarmaction');
    saveField('cancelact', 'cancelaction');
    
    // saving start and end times
    for (var i = 0;
    i < alarmno;
    i++) {
        saveField('level' + i + 'cond', 'l' + i + 'c', '1');
        saveField('level' + i + 'start', 'l' + i + 's', '0:00');
        saveField('level' + i + 'end', 'l' + i + 'e', '23:59');
        saveField('level' + i + 'autocan', 'l' + i + 'o', '0:00');
        saveField('level' + i + 'msg', 'l' + i + 'm');
        if (document.getElementById('l' + i + 'x').checked == true) {
            val = "armed";
        } else {
            val = "disarmed";
        }
        //FW_cmd(url + '?XHR=1&fwcsrf=' + csrfToken + '&cmd.' + name + '=attr%20' + name + '%20level' + i + 'xec%20' + val);
    }
    
    // acquiring data for each sensor
    var sarr = document.getElementsByName('sensor');
    for (var k = 0;
    k < sarr.length;
    k++) {
        nam = sarr[k].children[1].id;
        val = "";
        for (var i = 0;
        i < alarmno;
        i++) {
            if (sarr[k].children[1].children[i].checked == true) {
                val += "alarm" + i + ",";
            }
        }
        val += "|" + sarr[k].children[2].children[0].value;
        val += "|" + sarr[k].children[3].children[0].value;
        val += "|" + sarr[k].children[4].children[0].options[sarr[k].children[4].children[0].selectedIndex].value;
        save(nam, 'alarmSettings', val);
    }
    // acquiring data for each actor
    var aarr = document.getElementsByName('actor');
    for (var k = 0;
    k < aarr.length;
    k++) {
        nam = aarr[k].children[1].id;
        val = "";
        for (var i = 0;
        i < alarmno;
        i++) {
            //alert(" Checking "+k+" "+i)
            if (aarr[k].children[1].children[i].checked == true) {
                val += "alarm" + i + ",";
            }
        }
        val += "|" + aarr[k].children[2].children[0].value;
        val += "|" + aarr[k].children[3].children[0].value;
        val += "|" + aarr[k].children[4].children[0].value;
        save(nam, 'alarmSettings', val);
    }
    if (open == 0) {
        clearTimeout(timer);
        createNotifiers();
    }
}
