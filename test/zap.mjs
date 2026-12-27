// Zap server on real Node, with a fake ws and fake players (no npm package)
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { EventEmitter } from 'node:events';
import { createRequire } from 'node:module';

const { createApp, MAXFILE } = createRequire(import.meta.url)('../src/nexus/zap/server.js');
const tick = () => new Promise(r => setImmediate(r));

const ANA = { uuid: 'aaaa-1', name: 'Ana' }, BIA = { uuid: 'bbbb-2', name: 'Bia' }, CAIO = { uuid: 'cccc-3', name: 'Caio' };

function world(dir = fs.mkdtempSync(path.join(os.tmpdir(), 'zap-')), disk = fs) {
  const w = { dir, time: 1000000, timers: new Set(), out: [], online: [ANA, BIA, CAIO], here: [] };
  w.tickets = new Map();
  const players = Object.assign(new EventEmitter(), { list: async () => w.online, using: async () => w.here,
    redeem: async t => { const i = w.tickets.get(t); w.tickets.delete(t); if (!i) throw Object.assign(new Error('invalid ticket'), { code: 'ENOPLAYERS' }); return i; } });
  let wss;
  class WebSocketServer extends EventEmitter { constructor(o) { super(); wss = this; w.opts = o; } }
  let handler;
  const http = { createServer: f => { handler = f; return { listen() {}, close() {} }; } };
  w.app = createApp({
    http, WebSocketServer, fs: disk, path, players, dir, now: () => w.time, log: s => w.out.push(s),
    setTimeout: (f, ms) => { const t = { f, ms }; w.timers.add(t); return t; },
    clearTimeout: t => w.timers.delete(t),
  });
  w.fire = ms => { for (const t of [...w.timers]) if (t.ms === ms) { w.timers.delete(t); t.f(); } };
  w.players = players;
  w.get = url => { const res = { headers: {}, writeHead(s, h) { this.status = s; Object.assign(this.headers, h); }, end(b) { this.body = String(b ?? ''); } }; handler({ url, method: 'GET' }, res); return res; };
  w.connect = (remote = 'pc7', player) => {
    const s = Object.assign(new EventEmitter(), { got: [], closed: false });
    s.send = d => s.got.push(JSON.parse(d));
    s.close = s.terminate = () => { if (!s.closed) { s.closed = true; s.emit('close'); } };
    s.say = async o => { s.emit('message', Buffer.from(typeof o === 'string' ? o : JSON.stringify(o))); await tick(); await tick(); };
    s.last = t => s.got.filter(m => m.t === t).at(-1);
    s.all = t => s.got.filter(m => m.t === t);
    wss.emit('connection', s, { socket: { remoteAddress: remote, player } });
    return s;
  };
  // the player opens the server computer's screen and reads the code
  w.code = async p => {
    w.here = [p]; w.out.length = 0; players.emit('using', p); await tick();
    const c = w.out.join('\n').match(/\b\d{6}\b/);
    return c && c[0];
  };
  w.join = async (p, after) => {
    const s = w.connect(); await s.say({ t: 'hello', after });
    await s.say({ t: 'link', code: await w.code(p) });
    assert.equal(s.last('ready')?.me.name, p.name);
    return s;
  };
  return w;
}

const tests = {
  async 'identity only by the code shown on the server screen'() {
    const w = world(); await tick();
    const s = w.connect();
    await s.say({ t: 'hello', from: ANA.uuid, me: ANA });
    assert.equal(s.last('auth') && s.last('ready'), undefined);
    assert.ok(s.last('auth'));
    await s.say({ t: 'send', cid: 'x1', to: BIA.uuid, text: 'sou a Ana', from: ANA.uuid });
    assert.equal(s.last('ack'), undefined, 'unlinked cannot send');
    const code = await w.code(ANA);
    assert.match(code, /^\d{6}$/);
    await s.say({ t: 'link', code });
    assert.deepEqual(s.last('ready').me, { id: ANA.uuid, name: 'Ana' });
    assert.ok(s.last('ready').token.length >= 20);
    const s2 = w.connect(); await s2.say({ t: 'link', code });
    assert.equal(s2.last('ready'), undefined, 'code works once');
    const s3 = w.connect(); await s3.say({ t: 'hello', token: s.last('ready').token });
    assert.equal(s3.last('ready').me.name, 'Ana', 'the token works without a code');
    const s4 = w.connect(); await s4.say({ t: 'hello', token: 'chute' });
    assert.ok(s4.last('auth'));
  },
  async 'game ticket: enters without a code; challenge, computer and use are checked'() {
    const w = world(); await tick();
    const ticket = (s, t, over) => {
      w.tickets.set(t, { uuid: ANA.uuid, name: 'Ana', from: 7, challenge: s.last('auth').challenge, ...over });
      return s.say({ t: 'ticket', ticket: t });
    };
    const hello = async remote => { const s = w.connect(remote); await s.say({ t: 'hello' }); return s; };
    const s = await hello();
    assert.match(s.last('auth').challenge, /^[a-z0-9]{24}$/);
    await ticket(s, 'bom');
    assert.equal(s.last('ready')?.me.name, 'Ana');
    assert.ok(s.last('ready').token);
    const s2 = await hello();
    assert.notEqual(s2.last('auth').challenge, s.last('auth').challenge, 'one challenge per connection');
    await ticket(s2, 'outro-desafio', { challenge: s.last('auth').challenge });
    assert.deepEqual([s2.last('ready'), s2.last('error').code], [undefined, 'ticket']);
    await ticket(s2, 'segunda-chance');
    assert.equal(s2.last('ready'), undefined, 'the challenge is good for one attempt');
    const s3 = await hello('pc9');
    await ticket(s3, 'de-outro-pc');
    assert.equal(s3.last('ready'), undefined, 'the ticket is for computer 7, the connection says it is 9');
    const s4 = await hello();
    await s4.say({ t: 'ticket', ticket: 'inventado' });
    assert.equal(s4.last('error').code, 'ticket');
    const s5 = w.connect();
    await s5.say({ t: 'ticket', ticket: 'sem-hello' });
    assert.equal(s5.last('ready'), undefined);
  },
  async 'code: expires, drops after 5 errors, and does not leave with two people on screen'() {
    const w = world(); await tick();
    let code = await w.code(ANA);
    w.time += 121000;
    let s = w.connect(); await s.say({ t: 'link', code });
    assert.equal(s.last('error').code, 'badcode');
    code = await w.code(ANA);
    s = w.connect();
    for (let i = 0; i < 5; i++) await s.say({ t: 'link', code: code === '000000' ? '111111' : '000000' });
    await s.say({ t: 'link', code });
    assert.equal(s.last('ready'), undefined);
    code = await w.code(ANA);
    w.here = [ANA, BIA]; w.players.emit('using', BIA); await tick();
    await s.say({ t: 'link', code });
    assert.equal(s.last('ready'), undefined, 'another person opened the screen: the old code dies');
  },
  async 'direct message: ack, delivery, sent > delivered > read'() {
    const w = world(); await tick();
    const a = await w.join(ANA), b = await w.join(BIA);
    await a.say({ t: 'send', cid: 'c1', to: BIA.uuid, text: 'oi Bia' });
    const ack = a.last('ack');
    assert.equal(ack.cid, 'c1');
    const m = b.last('msg').m;
    assert.deepEqual([m.conv, m.from, m.text, m.seq], [ANA.uuid, ANA.uuid, 'oi Bia', ack.seq]);
    assert.equal(a.last('msg').m.cid, 'c1', 'the other screens of the sender also receive it');
    assert.equal(a.last('msg').m.conv, BIA.uuid);
    await b.say({ t: 'got', seq: m.seq });
    assert.deepEqual([a.last('conv').conv.got >= m.seq, a.last('conv').conv.read >= m.seq], [true, false]);
    await b.say({ t: 'read', conv: ANA.uuid, seq: m.seq });
    assert.ok(a.last('conv').conv.read >= m.seq);
    assert.equal(b.last('conv').conv.mine, m.seq);
    await b.say({ t: 'typing', to: ANA.uuid });
    assert.deepEqual([a.last('typing').conv, a.last('typing').from], [BIA.uuid, BIA.uuid]);
  },
  async 'keeps messages for people who are away, asks for what is missing, no duplicates even after a restart'() {
    const w = world(); await tick();
    const a = await w.join(ANA);
    const token = a.last('ready').token;
    await a.say({ t: 'send', cid: 'c1', to: BIA.uuid, text: 'um' });
    await a.say({ t: 'send', cid: 'c1', to: BIA.uuid, text: 'um' });
    assert.equal(a.all('ack').length, 2);
    assert.equal(a.all('ack')[0].seq, a.all('ack')[1].seq);
    await a.say({ t: 'send', cid: 'c2', to: BIA.uuid, text: 'dois' });
    const b = await w.join(BIA);
    assert.deepEqual(b.last('ready').msgs.map(m => m.text), ['um', 'dois']);
    assert.equal(b.last('ready').msgs[0].cid, undefined, 'the client id belongs only to the sender');
    const first = b.last('ready').msgs[0].seq;
    const w2 = world(w.dir); await tick();
    const a2 = w2.connect(); await a2.say({ t: 'hello', token, after: first });
    assert.deepEqual(a2.last('ready').msgs.map(m => [m.text, m.cid]), [['dois', 'c2']]);
    await a2.say({ t: 'send', cid: 'c2', to: BIA.uuid, text: 'dois' });
    await a2.say({ t: 'send', cid: 'c3', to: BIA.uuid, text: 'tres' });
    assert.equal(a2.all('ack')[0].seq, first + 1, 'repeated after restart');
    assert.equal(a2.all('ack')[1].seq, first + 2);
  },
  async 'group'() {
    const w = world(); await tick();
    const a = await w.join(ANA), b = await w.join(BIA), c = await w.join(CAIO);
    await a.say({ t: 'group', name: 'Base', members: [BIA.uuid, CAIO.uuid] });
    const g = b.last('conv').conv;
    assert.deepEqual([g.name, g.group, a.last('made').conv], ['Base', true, g.id]);
    assert.equal(g.members, 3, 'the page shows how many are in the group');
    await c.say({ t: 'send', cid: 'g1', to: g.id, text: 'alo' });
    for (const s of [a, b]) assert.deepEqual([s.last('msg').m.conv, s.last('msg').m.from], [g.id, CAIO.uuid]);
    await b.say({ t: 'got', seq: c.last('ack').seq });
    assert.ok(c.last('conv')?.conv.got < c.last('ack').seq || !c.last('conv'), 'delivered only when everyone has received it');
    await a.say({ t: 'got', seq: c.last('ack').seq });
    assert.ok(c.last('conv').conv.got >= c.last('ack').seq);
    await a.say({ t: 'group', name: 'Dupla', members: [BIA.uuid] });
    const id = a.last('made').conv;
    await c.say({ t: 'send', cid: 'g2', to: id, text: 'intruso' });
    assert.equal(c.last('error').code, 'to', 'someone outside the group cannot send');
  },
  async 'validates everything that arrives and limits the rate'() {
    const w = world(); await tick();
    const a = await w.join(ANA), b = await w.join(BIA);
    assert.ok(w.opts.maxPayload <= 8192);
    for (const bad of ['x', 'null', '[1]', '{"t":"send"}', { t: 'send', cid: 'k', to: BIA.uuid, text: '' }, { t: 'send', cid: 'k', to: BIA.uuid, text: 'x'.repeat(501) },
      { t: 'send', cid: 'k', to: 'ninguem', text: 'x' }, { t: 'send', cid: 'k', to: '__proto__', text: 'x' }, { t: 'send', cid: {}, to: BIA.uuid, text: 'x' },
      { t: 'group', name: 'n', members: 'bbbb-2' }, { t: 'group', name: '', members: [BIA.uuid] }, { t: 'read', conv: 'zz', seq: 1 }, { t: 'got', seq: -1 }, { t: 'toString' },
      { t: 'send', cid: 'pad', to: BIA.uuid, text: 'quadro grande demais', pad: 'y'.repeat(5000) }, 'x'.repeat(5000)]) await a.say(bad);
    assert.equal(b.all('msg').length, 0);
    w.time += 60000;
    await a.say({ t: 'send', cid: 'n', to: BIA.uuid, text: 'a\u0000b\nc' });
    assert.equal(b.last('msg').m.text, 'a b c');
    w.time += 60000;
    for (let i = 0; i < 30; i++) await a.say({ t: 'send', cid: 'r' + i, to: BIA.uuid, text: 'x' });
    assert.ok(b.all('msg').length <= 11, 'burst limited: ' + b.all('msg').length);
    assert.equal(a.last('error').code, 'rate');
    assert.equal(a.last('error').cid, 'r29');
    w.time += 5000;
    await a.say({ t: 'send', cid: 'r29', to: BIA.uuid, text: 'x' });
    assert.equal(a.last('ack').cid, 'r29');
  },
  async 'history with a cap, and a write that survives a shutdown midway'() {
    const w = world(); await tick();
    const a = await w.join(ANA);
    const token = a.last('ready').token;
    for (let i = 0; i < 100; i++) { w.time += 2000; await a.say({ t: 'send', cid: 'h' + i, to: BIA.uuid, text: i + ' ' + 'y'.repeat(490) }); }
    const files = fs.readdirSync(w.dir);
    assert.deepEqual(files.sort(), ['zap-a.json', 'zap-b.json', 'zap.log']);
    for (const f of files) assert.ok(fs.statSync(path.join(w.dir, f)).size <= MAXFILE, f);
    // the next write stops halfway through the file
    const half = f => (p, d) => { f(p, d.slice(0, d.length >> 1)); throw new Error('shut down'); };
    const cut = { ...fs, writeFileSync: half(fs.writeFileSync), appendFileSync: half(fs.appendFileSync) };
    const w2 = world(w.dir, cut); await tick();
    const a2 = w2.connect(); await a2.say({ t: 'hello', token });
    await a2.say({ t: 'send', cid: 'perdida', to: BIA.uuid, text: 'z' });
    assert.equal(a2.last('ack'), undefined, 'without saving, no ack');
    assert.equal(a2.last('error').code, 'disk');
    const w3 = world(w.dir); await tick();
    const a3 = w3.connect(); await a3.say({ t: 'hello', token });
    const msgs = a3.last('ready').msgs;
    assert.ok(msgs.at(-1).text.startsWith('99 '), 'the earlier history stays whole');
    assert.ok(msgs.length > 10 && msgs.length < 100);
  },
  async 'with full history, a new message does not rewrite everything'() {
    let written = 0;
    const count = f => (p, d) => { written += d.length; f(p, d); };
    const w = world(undefined, { ...fs, writeFileSync: count(fs.writeFileSync), appendFileSync: count(fs.appendFileSync) });
    await tick();
    const a = await w.join(ANA), b = await w.join(BIA);
    for (let i = 0; i < 80; i++) { w.time += 2000; await a.say({ t: 'send', cid: 'h' + i, to: BIA.uuid, text: i + ' ' + 'y'.repeat(490) }); }
    written = 0;
    for (let i = 0; i < 100; i++) {
      w.time += 2000;
      await a.say({ t: 'send', cid: 'n' + i, to: BIA.uuid, text: 'curta ' + i });
      await b.say({ t: 'got', seq: a.last('ack').seq });
      w.fire(30000);
    }
    assert.ok(written / 100 < 2000, 'bytes per message: ' + written / 100);
  },
  async 'what is only in the attachment comes back, and a cut line does not take the others with it'() {
    const w = world(); await tick();
    const a = await w.join(ANA);
    const token = a.last('ready').token;
    await a.say({ t: 'send', cid: 'j1', to: BIA.uuid, text: 'um' });
    fs.appendFileSync(path.join(w.dir, 'zap.log'), '\n{"seq":99,"te');
    const w2 = world(w.dir); await tick();
    const a2 = w2.connect(); await a2.say({ t: 'hello', token });
    await a2.say({ t: 'send', cid: 'j2', to: BIA.uuid, text: 'dois' });
    const w3 = world(w.dir); await tick();
    const a3 = w3.connect(); await a3.say({ t: 'hello', token });
    assert.deepEqual(a3.last('ready').msgs.map(m => m.text), ['um', 'dois']);
    assert.equal(a3.last('ready').convs[0].mine, a3.last('ready').msgs[1].seq, 'the read mark of the sender comes back too');
  },
  async 'a connection verified by the network gets in without a secret, and old tokens drop'() {
    const w = world(); await tick();
    const old = (await w.join(ANA)).last('ready').token;
    const v = w.connect('pc7', { uuid: ANA.uuid, name: 'Ana' });
    await v.say({ t: 'hello', token: 'qualquer' });
    assert.equal(v.last('ready').me.name, 'Ana');
    assert.deepEqual([v.last('ready').verified, v.last('ready').token], [true, undefined]);
    const s = w.connect(); await s.say({ t: 'hello', token: old });
    assert.equal(s.last('ready'), undefined, 'the token that passed without verification no longer works');
  },
  async 'who is online in the game'() {
    const w = world(); await tick();
    w.online = [ANA]; w.players.emit('leave', BIA); await tick();
    const a = await w.join(ANA);
    assert.deepEqual(a.last('ready').people, []);
    w.online = [ANA, BIA]; w.players.emit('join', BIA); await tick(); await tick();
    assert.deepEqual(a.last('people').people, [{ id: BIA.uuid, name: 'Bia', on: true }]);
    await a.say({ t: 'send', cid: 'c', to: BIA.uuid, text: 'fica guardada' });
    w.online = [ANA]; w.players.emit('leave', BIA); await tick(); await tick();
    assert.deepEqual(a.last('people').people, [{ id: BIA.uuid, name: 'Bia', on: false }]);
  },
  async 'call: rings, answered, live text, declined, busy and no answer'() {
    const w = world(); await tick();
    const a = await w.join(ANA), b = await w.join(BIA), b2 = await w.join(BIA), c = await w.join(CAIO);
    await a.say({ t: 'call', to: BIA.uuid });
    assert.equal(a.last('calling').name, 'Bia');
    assert.deepEqual([b.last('ring').name, b2.last('ring').name], ['Ana', 'Ana']);
    await c.say({ t: 'call', to: BIA.uuid });
    assert.equal(c.last('end').why, 'busy');
    await a.say({ t: 'draft', text: 'cedo' });
    assert.equal(b.last('draft'), undefined, 'before answering, nothing passes');
    await b.say({ t: 'answer', ok: true });
    assert.deepEqual([a.last('talk').name, b.last('talk').name], ['Bia', 'Ana']);
    assert.ok(b2.last('end'), 'the other screen stops ringing');
    await b2.say({ t: 'hang' });
    assert.equal(a.last('end'), undefined, 'only someone in the call hangs up');
    await a.say({ t: 'draft', text: 'o' });
    await a.say({ t: 'draft', text: 'oi' });
    assert.deepEqual(b.all('draft').map(d => d.text), ['o', 'oi']);
    await a.say({ t: 'draft', text: 'oi', line: true });
    assert.deepEqual([b.last('draft').line, a.last('draft').mine], [true, true]);
    b.close();
    assert.equal(a.last('end').why, 'dropped');
    await a.say({ t: 'call', to: BIA.uuid });
    await b2.say({ t: 'answer', ok: false });
    assert.equal(a.last('end').why, 'declined');
    await a.say({ t: 'call', to: BIA.uuid });
    w.fire(30000);
    assert.equal(a.last('end').why, 'no_answer');
    assert.equal(b2.last('end').why, 'no_answer');
    b2.close();
    await a.say({ t: 'call', to: BIA.uuid });
    assert.equal(a.last('end').why, 'not_on_zap');
  },
  async 'unlinked connections do not take all the slots'() {
    const w = world(); await tick();
    const a = await w.join(ANA);
    const idle = Array.from({ length: 40 }, () => w.connect());
    assert.equal(a.closed, false, 'whoever already joined stays');
    assert.equal(idle[0].closed, true, 'the oldest unlinked one leaves');
    assert.equal(idle.at(-1).closed, false);
    const b = await w.join(BIA);
    assert.equal(b.closed, false);
  },
  async 'serves the page'() {
    const w = world(); await tick();
    assert.match(w.get('/').body, /client\.js/);
    assert.match(w.get('/client.js').headers['Content-Type'], /javascript/);
    assert.equal(w.get('/../server.js').status, 404);
    assert.equal(w.get('/server.js').status, 404);
  },
};

let failed = 0;
for (const [name, f] of Object.entries(tests)) {
  try { await f(); console.log('ok    ' + name); }
  catch (e) { failed++; console.log('FAIL ' + name + '\n  ' + (e.stack || e).split('\n').slice(0, 6).join('\n  ')); }
}
console.log(failed ? failed + ' failures' : 'ZAP SERVER OK');
process.exit(failed ? 1 : 0);
