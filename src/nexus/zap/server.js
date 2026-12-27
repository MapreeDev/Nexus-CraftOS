'use strict';
// Zap server. Protocol: JSON over WebSocket, field t. Nothing the client sends says who it is.

const MAXFILE = 32768; // per history copy; there are two
const MAXLOG = 8192; // journal: what came after the last copy
const MAXFRAME = 4096, MAXTEXT = 500, MAXUSERS = 64, MAXGROUPS = 20, MAXSOCKETS = 24, MAXTOKENS = 3;
const CODE_MS = 120000, RING_MS = 30000, ABC = 'abcdefghijklmnopqrstuvwxyz0123456789';
const PAGES = { '/': ['client.html', 'text/html'], '/client.js': ['client.js', 'text/javascript'] };
// texts the player reads in the server's terminal; the client gets codes instead
const TEXT = {
  en: {
    busy: 'Zap: port {port} is already in use on this computer. Is Zap already running?',
    one_person: 'Zap: leave only one person with the screen open to see a code.',
    login_code: 'Zap: code for {name}: {code} (valid 2 min, do not pass it on)',
    at: 'Zap at http://localhost:{port} (from another computer: http://pc{id}:{port})',
    also: 'Zap also at http://{name}',
    no_name: 'Zap: no zap.local name ({err}); use http://pc{id}:{port}',
    login_hint: 'Zap: to sign in, open the screen of this computer and type the code in your Zap.',
  },
  pt: {
    busy: 'Zap: a porta {port} já está em uso neste computador. O Zap já está aberto?',
    one_person: 'Zap: deixe só uma pessoa com a tela aberta para ver um código.',
    login_code: 'Zap: código de {name}: {code} (vale 2 min, não passe a ninguém)',
    at: 'Zap em http://localhost:{port} (de outro computador: http://pc{id}:{port})',
    also: 'Zap também em http://{name}',
    no_name: 'Zap: sem o nome zap.local ({err}); use http://pc{id}:{port}',
    login_hint: 'Zap: para entrar, abra a tela deste computador e digite o código no seu Zap.',
  },
};
const fill = (s, args) => s.replace(/\{(\w+)\}/g, (_, k) => args[k]);

const has = (o, k) => Object.prototype.hasOwnProperty.call(o, k);
const clean = (s, max) => {
  if (typeof s !== 'string' || s.length > max) return '';
  return s.replace(/[\u0000-\u001f\u007f]+/g, ' ').trim();
};
const count = n => Number.isInteger(n) && n >= 0;

function createApp({ http, WebSocketServer, fs, path, players, dir, lang = 'en', now = Date.now, random = Math.random,
  log = console.log, notify = log, setTimeout: after = setTimeout, clearTimeout: stop = clearTimeout }) {
  const ui = TEXT[has(TEXT, lang) ? lang : 'en'];
  // ===== disk: two alternating copies; a power cut in the middle only damages the one being written.
  // New messages and read marks go to a journal: the copies are rewritten only when it fills up =====
  const journal = path.join(dir, 'zap.log');
  const slot = n => path.join(dir, n % 2 ? 'zap-b.json' : 'zap-a.json');
  let db = { n: 0, seq: 0, gn: 0, users: {}, groups: {}, msgs: [] };
  fs.mkdirSync(dir, { recursive: true });
  for (const i of [0, 1]) {
    try {
      const d = JSON.parse(String(fs.readFileSync(slot(i))));
      if (d.n > db.n) db = d;
    } catch (e) { /* copy missing or cut */ }
  }
  const members = key => has(db.groups, key) ? db.groups[key].members : key.split('|');
  // one journal line: a message, {u, got} or {u, k, read}
  function replay(e) {
    if (e.seq) {
      if (e.seq <= db.seq || !members(e.key).every(u => has(db.users, u))) return;
      db.msgs.push(e);
      db.seq = e.seq;
      db.users[e.from].read[e.key] = e.seq;
    } else if (has(db.users, e.u)) {
      const u = db.users[e.u];
      if (e.k) u.read[e.k] = Math.max(u.read[e.k] || 0, e.read);
      else u.got = Math.max(u.got, e.got);
    }
  }
  let logged = 0;
  try {
    const text = String(fs.readFileSync(journal));
    logged = text.length;
    for (const line of text.split('\n')) {
      try { replay(JSON.parse(line)); } catch (e) { /* empty or cut line */ }
    }
  } catch (e) { /* no journal */ }

  // ASCII only: characters = bytes, so the size limit is real
  const encode = v => JSON.stringify(v).replace(/[\u0080-\uffff]/g, c => '\\u' + ('000' + c.charCodeAt(0).toString(16)).slice(-4));
  function save() {
    db.n++;
    let s = encode(db);
    while (s.length > MAXFILE && db.msgs.length) {
      for (let over = s.length - MAXFILE; over > 0 && db.msgs.length;) over -= encode(db.msgs.shift()).length + 1;
      const kept = new Set(db.msgs.map(m => m.key));
      for (const u of Object.values(db.users)) for (const k of Object.keys(u.read)) if (!kept.has(k)) delete u.read[k];
      s = encode(db);
    }
    try {
      fs.writeFileSync(slot(db.n), s);
    } catch (e) {
      db.n--;
      log('Zap: could not save the history: ' + e.message);
      return false;
    }
    try {
      fs.writeFileSync(journal, '');
      logged = 0;
    } catch (e) { /* writing the journal again duplicates nothing */ }
    return true;
  }
  // only the journal's end is written; when it is full (or the write fails), a whole copy is rewritten
  function record(entry) {
    const line = '\n' + encode(entry); // the newline goes first: a cut line does not take the next one with it
    if (logged + line.length > MAXLOG) return save();
    try {
      fs.appendFileSync(journal, line);
      logged += line.length;
      return true;
    } catch (e) {
      return save();
    }
  }

  // ===== who is who =====
  const sockets = new Set();
  let online = [];
  const to = (s, o) => s.send(JSON.stringify(o));
  const of = uuid => Array.from(sockets).filter(s => s.uuid === uuid);
  const send = (uuid, o) => of(uuid).forEach(s => to(s, o));
  const isOnline = uuid => online.some(p => p.uuid === uuid);
  const known = uuid => typeof uuid === 'string' && (has(db.users, uuid) || isOnline(uuid));
  const nameOf = uuid => has(db.users, uuid) ? db.users[uuid].name : (online.find(p => p.uuid === uuid) || {}).name;
  function user(uuid) {
    if (!has(db.users, uuid)) {
      if (Object.keys(db.users).length >= MAXUSERS) return null;
      db.users[uuid] = { name: nameOf(uuid), got: 0, read: {}, tok: [] };
    }
    return db.users[uuid];
  }
  function people(me) {
    const ids = new Set(Object.keys(db.users).concat(online.map(p => p.uuid)));
    ids.delete(me);
    return Array.from(ids, id => ({ id, name: nameOf(id), on: isOnline(id) }));
  }
  async function refresh() {
    try { online = await players.list() || []; } catch (e) { online = []; log('Zap: no players: ' + (e.code || e.message)); }
    for (const s of sockets) if (s.uuid) to(s, { t: 'people', people: people(s.uuid) });
  }
  // the code only shows on this computer's screen, to the one person who has it open
  let pending = null;
  async function offer() {
    let here = [];
    try { here = await players.using() || []; } catch (e) { log('Zap: no players: ' + (e.code || e.message)); }
    pending = null;
    if (here.length > 1) return notify(ui.one_person);
    if (!here.length) return;
    const code = ('00000' + Math.floor(random() * 1e6)).slice(-6);
    pending = { uuid: here[0].uuid, name: here[0].name, code, until: now() + CODE_MS, tries: 5 };
    notify(fill(ui.login_code, { name: pending.name, code }));
  }
  players.on('using', offer);
  players.on('join', refresh);
  players.on('leave', refresh);
  refresh();
  offer();
  log(ui.login_hint);

  // ===== conversations: key "uuid|uuid" or "gN"; for the client, the other uuid or "gN" =====
  const idFor = (key, me) => has(db.groups, key) ? key : members(key).find(u => u !== me);
  function keyOf(me, id) {
    if (typeof id !== 'string') return null;
    if (has(db.groups, id)) return db.groups[id].members.includes(me) ? id : null;
    return id !== me && known(id) ? [me, id].sort().join('|') : null;
  }
  function view(key, me) {
    const others = members(key).filter(u => u !== me).map(u => db.users[u]);
    const least = f => others.length ? Math.min(...others.map(u => u ? f(u) : 0)) : 0;
    const g = has(db.groups, key) ? db.groups[key] : null;
    return {
      id: idFor(key, me), name: g ? g.name : nameOf(idFor(key, me)), group: !!g, members: g ? g.members.length : undefined,
      got: least(u => u.got), read: least(u => u.read[key] || 0), mine: db.users[me].read[key] || 0,
    };
  }
  const tell = (key, except) => members(key).forEach(u => { if (u !== except && has(db.users, u)) send(u, { t: 'conv', conv: view(key, u) }); });
  const wire = (m, me) => ({ seq: m.seq, conv: idFor(m.key, me), from: m.from, text: m.text, at: m.at, cid: m.from === me ? m.cid : undefined });

  function ready(s, token, last) {
    const me = s.uuid, mine = db.msgs.filter(m => members(m.key).includes(me));
    const keys = new Set(mine.map(m => m.key).concat(Object.keys(db.groups).filter(g => db.groups[g].members.includes(me))));
    to(s, {
      t: 'ready', me: { id: me, name: db.users[me].name }, token, verified: !!s.player, people: people(me),
      convs: Array.from(keys, k => view(k, me)), msgs: mine.filter(m => m.seq > last).map(m => wire(m, me)),
    });
  }
  function enter(s, uuid, token, last) {
    if (of(uuid).length >= MAXTOKENS) of(uuid)[0].close();
    s.uuid = uuid;
    ready(s, token, count(last) ? last : 0);
  }

  // a token lets the page come back without proving who it is again
  const secret = () => {
    let s = '';
    while (s.length < 24) s += ABC[Math.floor(random() * ABC.length)];
    return s;
  };
  // uuid and name always come from the game (code on the server screen, ticket or verified connection)
  function login(s, who, last) {
    const u = user(who.uuid);
    if (!u) return fail(s, 'full');
    u.name = who.name;
    // a verified network connection signs in by itself: no secret to copy, and old tokens drop
    const token = s.player ? undefined : secret();
    u.tok = s.player ? [] : u.tok.concat(token).slice(-MAXTOKENS);
    save();
    enter(s, who.uuid, token, last);
  }

  // ===== calls: only ringing and live text, nothing goes to disk =====
  const calls = new Set();
  const callOf = uuid => Array.from(calls).find(c => c.a === uuid || c.b === uuid);
  const sides = c => [c.from].concat(c.to ? [c.to] : of(c.b));
  function hang(c, why) {
    calls.delete(c);
    stop(c.timer);
    sides(c).forEach(s => { if (sockets.has(s)) to(s, { t: 'end', why }); });
  }

  // ===== requests =====
  const fail = (s, code, cid) => to(s, { t: 'error', code, cid });
  // token bucket: bursts of cap, refilled at rate per second
  function take(owner, name, cap, rate) {
    const b = owner[name] || (owner[name] = { n: cap, at: now() });
    b.n = Math.min(cap, b.n + (now() - b.at) * rate / 1000);
    b.at = now();
    if (b.n < 1) return false;
    b.n--;
    return true;
  }
  const limits = {};
  const COSTLY = { send: 1, group: 1, call: 1 };
  const anonymous = {
    hello(s, m) {
      if (s.player) return login(s, s.player, m.after);
      const found = typeof m.token === 'string' && Object.keys(db.users).find(u => db.users[u].tok.includes(m.token));
      if (found) return enter(s, found, m.token, m.after);
      s.challenge = secret();
      to(s, { t: 'auth', challenge: s.challenge });
    },
    // game ticket (players.ticket): proves who had the screen of computer `from` open
    ticket(s, m) {
      const challenge = s.challenge;
      s.challenge = null;
      if (!challenge || typeof m.ticket !== 'string' || m.ticket.length > 64) return fail(s, 'ticket');
      players.redeem(m.ticket).then(who => {
        if (!sockets.has(s) || s.uuid) return;
        // rednet lets the sender lie: at least it must match the ticket's computer
        if (who.challenge !== challenge || 'pc' + who.from !== s.from) return fail(s, 'ticket');
        login(s, who, m.after);
      }).catch(() => fail(s, 'ticket'));
    },
    link(s, m) {
      const p = pending;
      if (!p || now() > p.until) return fail(s, 'badcode');
      if (m.code !== p.code) {
        if (!--p.tries) pending = null;
        return fail(s, 'badcode');
      }
      pending = null;
      login(s, p, m.after);
    },
  };
  const commands = {
    send(s, m) {
      const cid = typeof m.cid === 'string' && /^[\w-]{1,40}$/.test(m.cid) ? m.cid : null;
      const text = clean(m.text, MAXTEXT);
      if (!cid || !text) return fail(s, 'bad', cid);
      let msg = db.msgs.find(x => x.from === s.uuid && x.cid === cid);
      if (!msg) {
        const people_ = Object.keys(db.users).length;
        const key = keyOf(s.uuid, m.to);
        if (!key || !members(key).every(u => user(u))) return fail(s, 'to', cid);
        msg = { seq: ++db.seq, key, from: s.uuid, text, at: now(), cid };
        db.msgs.push(msg);
        const me = db.users[s.uuid], before = me.read[key];
        me.read[key] = msg.seq;
        // new people in the list only exist in the whole copy
        if (!(Object.keys(db.users).length > people_ ? save() : record(msg))) {
          db.msgs.pop();
          db.seq--;
          me.read[key] = before;
          return fail(s, 'disk', cid);
        }
        members(key).forEach(u => send(u, { t: 'msg', m: wire(msg, u) }));
        tell(key);
      }
      to(s, { t: 'ack', cid, seq: msg.seq });
    },
    got(s, m) {
      const u = db.users[s.uuid];
      if (!count(m.seq) || m.seq <= u.got || m.seq > db.seq) return;
      const keys = new Set(db.msgs.filter(x => x.seq > u.got && x.seq <= m.seq && members(x.key).includes(s.uuid)).map(x => x.key));
      u.got = m.seq;
      keys.forEach(k => tell(k, s.uuid));
      record({ u: s.uuid, got: m.seq });
    },
    read(s, m) {
      const u = db.users[s.uuid], key = keyOf(s.uuid, m.conv);
      if (!key || !count(m.seq) || m.seq > db.seq || m.seq <= (u.read[key] || 0)) return;
      u.read[key] = m.seq;
      tell(key);
      record({ u: s.uuid, k: key, read: m.seq });
    },
    group(s, m) {
      const name = clean(m.name, 24);
      if (!name || !Array.isArray(m.members) || m.members.length > 16 || !m.members.every(known)) return fail(s, 'bad');
      const all = Array.from(new Set([s.uuid].concat(m.members)));
      if (all.length < 2 || Object.keys(db.groups).length >= MAXGROUPS || !all.every(u => user(u))) return fail(s, 'full');
      const id = 'g' + ++db.gn;
      db.groups[id] = { name, members: all };
      if (!save()) {
        delete db.groups[id];
        return fail(s, 'disk');
      }
      tell(id);
      to(s, { t: 'made', conv: id });
    },
    typing(s, m) {
      const key = keyOf(s.uuid, m.to);
      if (key) members(key).forEach(u => { if (u !== s.uuid) send(u, { t: 'typing', conv: idFor(key, u), from: s.uuid }); });
    },
    call(s, m) {
      if (!known(m.to) || m.to === s.uuid) return fail(s, 'to');
      const why = !of(m.to).length ? 'not_on_zap' : callOf(m.to) || callOf(s.uuid) ? 'busy' : null;
      if (why) return to(s, { t: 'end', why });
      const c = { from: s, to: null, a: s.uuid, b: m.to };
      c.timer = after(() => hang(c, 'no_answer'), RING_MS);
      calls.add(c);
      to(s, { t: 'calling', name: nameOf(m.to) });
      send(m.to, { t: 'ring', name: nameOf(s.uuid) });
    },
    answer(s, m) {
      const c = callOf(s.uuid);
      if (!c || c.to || c.b !== s.uuid) return;
      if (m.ok !== true) return hang(c, 'declined');
      stop(c.timer);
      c.to = s;
      of(c.b).forEach(x => { if (x !== s) to(x, { t: 'end', why: 'answered_elsewhere' }); });
      to(c.from, { t: 'talk', name: nameOf(c.b) });
      to(s, { t: 'talk', name: nameOf(c.a) });
    },
    draft(s, m) {
      const c = callOf(s.uuid);
      if (!c || !c.to || (c.from !== s && c.to !== s) || typeof m.text !== 'string' || m.text.length > MAXTEXT) return;
      const text = m.text.replace(/[\u0000-\u001f\u007f]+/g, ' ');
      to(c.from === s ? c.to : c.from, { t: 'draft', text, line: m.line === true });
      if (m.line === true) to(s, { t: 'draft', text, line: true, mine: true });
    },
    hang(s) {
      const c = callOf(s.uuid);
      if (c && (c.from === s || c.to === s || (!c.to && c.b === s.uuid))) hang(c, 'hung_up');
    },
  };

  function receive(s, data) {
    let m;
    const raw = String(data);
    if (raw.length > MAXFRAME) return;
    try { m = JSON.parse(raw); } catch (e) { return; }
    if (!m || typeof m.t !== 'string') return;
    const owner = s.uuid ? limits[s.uuid] || (limits[s.uuid] = {}) : s.limits || (s.limits = {});
    if (!take(owner, 'all', 60, 10)) return m.t === 'send' ? fail(s, 'rate', m.cid) : undefined;
    const table = s.uuid ? commands : anonymous;
    if (!has(table, m.t)) return;
    if (s.uuid && has(COSTLY, m.t) && !take(owner, 'costly', 10, 1)) return fail(s, 'rate', m.cid);
    table[m.t](s, m);
  }

  const server = http.createServer((req, res) => {
    const page = has(PAGES, req.url) && PAGES[req.url];
    if (!page) {
      res.writeHead(404, { 'Content-Type': 'text/plain' });
      return res.end('not found');
    }
    res.writeHead(200, { 'Content-Type': page[1] + '; charset=utf-8' });
    res.end(fs.readFileSync(path.join(__dirname, page[0])));
  });
  new WebSocketServer({ server, maxPayload: 8192 }).on('connection', (s, req) => {
    if (sockets.size >= MAXSOCKETS) {
      const idle = Array.from(sockets).find(x => !x.uuid);
      if (!idle) return s.close();
      sockets.delete(idle);
      idle.close();
    }
    sockets.add(s);
    s.from = req.socket.remoteAddress; // "pcN", as rednet declared it
    s.player = req.socket.player; // who it is, once the game network checked it
    s.on('error', () => s.terminate());
    s.on('message', data => {
      try { receive(s, data); } catch (e) { log('Zap: ' + (e.stack || e)); }
    });
    s.on('close', () => {
      sockets.delete(s);
      for (const c of Array.from(calls)) if (c.from === s || c.to === s || (!c.to && !of(c.b).length)) hang(c, 'dropped');
    });
  });
  return { server };
}

module.exports = { createApp, MAXFILE };

if (require.main === module) {
  const path = require('path');
  const lang = require('craftos').settings.get('nexus.lang') === 'pt' ? 'pt' : 'en';
  const { server } = createApp({
    http: require('http'), WebSocketServer: require('ws').WebSocketServer, fs: require('fs'), path,
    players: require('craftos').players, dir: process.argv[3] || path.join(__dirname, 'dados'),
    lang, notify: require('craftos').notify,
  });
  const port = Number(process.argv[2]) || 80;
  server.on('error', e => {
    if (e.code !== 'EADDRINUSE') throw e;
    console.log(fill(TEXT[lang].busy, { port }));
    process.exit(1);
  });
  server.listen(port, () => {
    const { os, rednet, dns } = require('craftos');
    const say = (key, args) => console.log(fill(TEXT[lang][key], { port, id: os.getComputerID(), ...args }));
    say('at');
    // the zap.local name is a convenience: if another computer has it (or Nexus has no DNS), Zap keeps going by pcN
    dns.register('zap', port).then(
      name => say('also', { name }),
      e => say('no_name', { err: e.message }));
    if (port !== 80) return;
    // the browser shows Zap on the home page while the server announces itself
    try {
      rednet.host('nexus-zap', 'pc' + os.getComputerID());
      process.on('exit', () => rednet.unhost('nexus-zap'));
    } catch (e) { console.log('Zap: no network announcement: ' + e.message); }
  });
}
