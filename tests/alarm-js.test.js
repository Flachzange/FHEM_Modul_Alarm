// Checks what alarm_set() in www/pgm2/alarm.js sends. The page and FW_cmd are stubbed.
const test = require('node:test');
const assert = require('node:assert');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

const SPECIAL = `{"a" ne 'b' && 1+1 ? "50%25 #ü" : a\\|b;$x=1}`;

function page(value = SPECIAL) {
    const sent = [], messages = [], timers = new Map();
    const input = value => ({ children: [{ value }] });
    const row = (name, last) => ({
        getAttribute: () => name,
        children: [{}, { children: [{ checked: true }] }, input(SPECIAL), input(SPECIAL), last]
    });
    const select = { children: [{ options: [{ value: 'on' }], selectedIndex: 0 }] };
    const context = vm.createContext({
        alarmno: 1,
        XMLHttpRequest: function () { this.open = this.send = () => {}; this.getResponseHeader = () => 'token'; },
        document: {
            location: { href: '', pathname: '/fhem', protocol: 'http:', host: 'fhem' },
            getElementById: () => ({ value }),
            getElementsByName: name => [name == 'sensor' ? row('Sensor', select) : row('Actor', input('0:05'))]
        },
        $: () => ({ on: () => {} }),
        FW_cmd: (url, callback) => sent.push({ url, callback }),
        FW_errmsg: text => messages.push(text),
        setTimeout: fn => { const id = {}; timers.set(id, fn); return id; },
        clearTimeout: id => timers.delete(id)
    });
    vm.runInContext(fs.readFileSync(path.join(__dirname, '../www/pgm2/alarm.js'), 'utf8'), context);
    context.alarm_set('Alarm');
    // decode like FW_digestCgi in 01_FHEMWEB.pm
    const command = url => decodeURIComponent(url.split('&').find(p => p.startsWith('cmd.')).replace(/\+/g, ' ').replace(/^[^=]*=/, ''));
    return { sent, messages, timers, command, creates: () => sent.filter(r => r.url.includes('CreateNotifiers')).length };
}

test('all values arrive unchanged', () => {
    const { sent, command } = page();
    const commands = sent.map(r => command(r.url).replace(/ +/g, ' '));
    const names = ['armdelay', 'armwait', 'armact', 'disarmact', 'cancelact',
        ...['cond', 'start', 'end', 'autocan', 'msg'].map(n => 'level0' + n)];
    assert.deepStrictEqual(commands, [
        ...names.map(n => `attr Alarm ${n} ${SPECIAL}`),
        `attr Sensor alarmSettings alarm0,|${SPECIAL}|${SPECIAL}|on`,
        `attr Actor alarmSettings alarm0,|${SPECIAL}|${SPECIAL}|0:05`
    ]);
});

for (const empty of ['', ' ']) {
    test(`empty fields ("${empty}") save the default or delete the attribute`, () => {
        const { sent, command } = page(empty);
        assert.deepStrictEqual(sent.slice(0, 10).map(r => command(r.url)), [
            'attr Alarm armdelay 0:00',
            ...['armwait', 'armact', 'disarmact', 'cancelact'].map(n => `deleteattr Alarm ${n}`),
            'attr Alarm level0cond 1', 'attr Alarm level0start 0:00', 'attr Alarm level0end 23:59',
            'attr Alarm level0autocan 0:00', 'deleteattr Alarm level0msg'
        ]);
    });
}

test('notifiers are created once, after all answers in any order', () => {
    const { sent, messages, timers, creates } = page();
    const saves = sent.slice().reverse();
    saves.forEach((r, i) => {
        assert.strictEqual(creates(), 0, `before answer ${i + 1} of ${saves.length}`);
        r.callback('');
    });
    assert.strictEqual(creates(), 1);
    assert.strictEqual(timers.size, 0);
    assert.deepStrictEqual(messages, []);
});

test('missing answers are reported and do not create notifiers', () => {
    const { sent, messages, timers, creates } = page();
    const saves = sent.slice();
    saves.slice(1).forEach(r => r.callback(''));
    assert.strictEqual(timers.size, 1);
    [...timers.values()][0]();
    assert.match(messages[0], /not completely saved/);
    assert.strictEqual(creates(), 0);
    saves[0].callback('');
    assert.strictEqual(messages[1], '', 'the message disappears when the last answer arrives');
    assert.strictEqual(creates(), 1);
});
