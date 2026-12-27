(function () {
  var $ = function (id) { return document.getElementById(id); };
  var ws, me, token = localStorage.getItem('zap'), ready = false, delay = 1000;
  var convs = {}, people = [], msgs = [], last = 0;
  var approved = false, upgraded = false;
  var outbox = [], flying = false, serial = 0, run = Math.random().toString(36).slice(2, 8);
  var view = 'auth', open = null, picks = {}, typingAt = -1e9, typing = null, typingTimer, call = null, ringTimer, statusTimer;
  var items = {}, order = [], page = 0;
  // what is drawn of the open conversation, newest first as in the tree; upto: last confirmed message in it
  var shown = null, entries = [], upto = 0;
  var NEXUS = /Nexus/.test(navigator.userAgent);
  // the game font has no check marks
  var TICK = NEXUS ? { sending: '...', sent: 'v', delivered: 'vv', read: 'vv' } : { sending: '…', sent: '✓', delivered: '✓✓', read: '✓✓' };
  var lang = /^pt/i.test(navigator.language || '') ? 'pt' : 'en';
  var TEXT = {
    en: {
      connecting: 'connecting...', auth_instructions: 'Open the screen of the Zap server computer and type the code shown there. If the browser asks, just approve.',
      enter: 'Enter', new_group: 'New group', back: 'Back', pick_chat: 'Pick a conversation', call: 'Call', message: 'Message', send: 'Send',
      group_name: 'Group name', create: 'Create', answer: 'Answer', decline: 'Decline', type_here: 'Type', hang_up: 'Hang up',
      err_badcode: 'wrong or expired code: reopen the server screen', err_full: 'server is full', err_disk: 'the server could not save',
      err_ticket: 'could not confirm who you are: use the code', err_to: 'invalid recipient', err_bad: 'message refused',
      err_rate: 'too fast: wait a moment', group: 'group', online: 'online', offline: 'offline', sending: 'sending', read: 'read',
      delivered: 'delivered', sent: 'sent', more: 'More', pick_hint: 'Messages and calls with the players of this server.', today: 'Today',
      yesterday: 'Yesterday', unread: '{n} unread', members: '{n} members', is_calling: '{who} is calling', calling: 'calling {who}...', live_with: 'Live with {who}',
      call_ended: 'call ended: {why}', typing: '{name} typing...', conn_dropped: 'connection dropped',
      reconnecting: 'no connection, reconnecting...', declined: 'declined', no_websocket: 'this browser has no WebSocket: update Nexus',
      not_on_zap: 'not on Zap', busy: 'busy', no_answer: 'no answer', answered_elsewhere: 'answered on another screen',
      hung_up: 'hung up', dropped: 'dropped',
    },
    pt: {
      connecting: 'conectando...', auth_instructions: 'Abra a tela do computador do servidor do Zap e digite o código que aparece. Se o navegador perguntar, basta aprovar.',
      enter: 'Entrar', new_group: 'Novo grupo', back: 'Voltar', pick_chat: 'Escolha uma conversa', call: 'Chamar', message: 'Mensagem', send: 'Enviar',
      group_name: 'Nome do grupo', create: 'Criar', answer: 'Atender', decline: 'Recusar', type_here: 'Escreva', hang_up: 'Desligar',
      err_badcode: 'código errado ou vencido: reabra a tela do servidor', err_full: 'servidor lotado', err_disk: 'o servidor não conseguiu gravar',
      err_ticket: 'não deu para confirmar quem você é: use o código', err_to: 'destinatário inválido', err_bad: 'mensagem recusada',
      err_rate: 'muito rápido: espere um pouco', group: 'grupo', online: 'online', offline: 'fora', sending: 'enviando', read: 'lido',
      delivered: 'entregue', sent: 'enviado', more: 'Mais', pick_hint: 'Mensagens e chamadas com os jogadores deste servidor.', today: 'Hoje',
      yesterday: 'Ontem', unread: '{n} nova(s)', members: '{n} membros', is_calling: '{who} está chamando', calling: 'chamando {who}...', live_with: 'Ao vivo com {who}',
      call_ended: 'chamada encerrada: {why}', typing: '{name} digitando...', conn_dropped: 'conexão caiu',
      reconnecting: 'sem conexão, reconectando...', declined: 'recusada', no_websocket: 'este navegador não tem WebSocket: atualize o Nexus',
      not_on_zap: 'fora do Zap', busy: 'ocupado', no_answer: 'sem resposta', answered_elsewhere: 'atendida em outra tela',
      hung_up: 'desligou', dropped: 'caiu',
    },
  };
  function T(key, args) {
    return TEXT[lang][key].replace(/\{(\w+)\}/g, function (_, k) { return args[k]; });
  }
  // the static parts of the page, in the language in use
  function translate() {
    Array.prototype.forEach.call(document.querySelectorAll('[data-t]'), function (e) { e.textContent = T(e.getAttribute('data-t')); });
    Array.prototype.forEach.call(document.querySelectorAll('[data-tp]'), function (e) { e.placeholder = T(e.getAttribute('data-tp')); });
  }

  // all outside text goes in through textContent: nothing becomes HTML
  function el(tag, cls, text) {
    var e = document.createElement(tag);
    if (cls) e.className = cls;
    if (text !== undefined) e.textContent = text;
    return e;
  }
  function add(box, list) { list.forEach(function (c) { box.appendChild(c); }); return box; }
  // only what changed is written: drawing in the game is slow
  function setText(e, text) { if (e.textContent !== text) e.textContent = text; }
  function setClass(e, cls) { if (e.className !== cls) e.className = cls; }
  function send(o) { if (ws && ws.readyState === 1) ws.send(JSON.stringify(o)); }
  function status(s) { clearTimeout(statusTimer); $('status').textContent = s || ''; $('status').style.display = s ? 'block' : 'none'; }
  function show(v) { view = v; document.body.className = NEXUS ? v + ' nexus' : v; }
  function cut(s, n) { return s.length > n ? s.slice(0, n - 1) + '~' : s; }
  // the same colour and letter for a person everywhere
  function hue(id) {
    for (var i = 0, n = 0; i < id.length; i++) n += id.charCodeAt(i);
    return 'c' + n % 4;
  }
  function initial(name) { return name.charAt(0).toUpperCase(); }
  function face(e, id, name, size) {
    setClass(e, 'av ' + (size || '') + ' ' + hue(id));
    setText(e, initial(name));
  }
  function two(n) { return (n < 10 ? '0' : '') + n; }
  function clock(at) { var d = new Date(at); return two(d.getHours()) + ':' + two(d.getMinutes()); }
  function dayOf(at) { return new Date(at).toDateString(); }
  function date(at) { var d = new Date(at); return two(d.getDate()) + '/' + two(d.getMonth() + 1); }
  function dayName(at) {
    if (dayOf(at) === dayOf(Date.now())) return T('today');
    if (dayOf(at) === dayOf(Date.now() - 86400000)) return T('yesterday');
    return date(at) + '/' + new Date(at).getFullYear();
  }
  function wide() { return window.innerWidth >= 700; }
  function nameOf(id) {
    if (me && id === me.id) return me.name;
    var p = people.filter(function (x) { return x.id === id; })[0];
    return p ? p.name : '?';
  }

  // ===== list =====
  function lastOf(id) {
    for (var i = msgs.length - 1; i >= 0; i--) if (msgs[i].conv === id) return msgs[i];
  }
  function unreadIn(id) {
    var c = convs[id];
    return msgs.filter(function (m) { return c && m.conv === id && m.from !== me.id && m.seq > c.mine; });
  }
  function isOn(id) { return people.some(function (p) { return p.id === id && p.on; }); }
  function item(id) {
    if (items[id]) return items[id];
    var it = { el: el('div', 'item'), av: el('div'), dot: el('div', 'dot'), name: el('div'), time: el('div', 'time'), text: el('div', 'muted'), badge: el('div', 'badge') };
    var mid = add(el('div', 'mid'), [add(el('div', 'line'), [it.name, it.time]), add(el('div', 'line'), [it.text, it.badge])]);
    add(it.el, [it.av, it.dot, mid]);
    it.el.onclick = function () { openChat(id); };
    return items[id] = it;
  }
  function drawItem(id, name, group) {
    var it = item(id), m = lastOf(id), unread = unreadIn(id).length;
    var says = m && (group || m.from === me.id) ? nameOf(m.from) + ': ' : '';
    face(it.av, id, name);
    setText(it.dot, !group && isOn(id) ? '•' : '');
    setClass(it.dot, !group && isOn(id) ? 'dot on' : 'dot');
    setText(it.name, cut(name, 20));
    setText(it.time, !m ? '' : dayOf(m.at) === dayOf(Date.now()) ? clock(m.at) : date(m.at));
    setText(it.text, m ? cut(says + m.text, 25) : ' ');
    setText(it.badge, unread ? String(unread) : '');
    setClass(it.badge, unread ? 'badge on' : 'badge');
    it.cls = 'item' + (id === open ? ' sel' : '') + (unread ? ' unread' : '');
    return { id: id, at: m ? m.seq : 0 };
  }
  function drawList() {
    if (!me) return;
    var rows = Object.keys(convs).filter(function (id) { return convs[id].group; })
      .map(function (id) { return drawItem(id, convs[id].name, true); })
      .concat(people.map(function (p) { return drawItem(p.id, p.name); }));
    rows.forEach(function (r, i) { r.i = i; });
    rows.sort(function (a, b) { return b.at - a.at || a.i - b.i; });
    // a row moves only when its place changed
    rows.forEach(function (r, i) {
      if (order[i] === r.id) return;
      var was = order.indexOf(r.id);
      if (was >= 0) order.splice(was, 1);
      $('convs').insertBefore(items[r.id].el, order[i] ? items[order[i]].el : null);
      order.splice(i, 0, r.id);
    });
    turn();
    face($('mine-av'), me.id, me.name);
    setText($('me'), me.name);
  }

  // the game has no scrolling inside the page: a list longer than the screen is shown in pages
  function turn() {
    var rows = window.innerHeight - 36, fit = !NEXUS || order.length * 36 <= rows ? order.length : Math.max(1, Math.floor((rows - 12) / 36));
    if (page * fit >= order.length) page = 0;
    order.forEach(function (id, i) { setClass(items[id].el, items[id].cls + (i >= page * fit && i < (page + 1) * fit ? '' : ' off')); });
    $('more').style.display = fit < order.length ? 'block' : 'none';
  }

  // ===== conversation =====
  function mark(m) {
    if (!m.seq) return 'sending';
    var c = convs[m.conv];
    return m.seq <= c.read ? 'read' : m.seq <= c.got ? 'delivered' : 'sent';
  }
  // the game has no scrolling inside the page: it keeps what can fit on screen; a browser keeps a scrollback
  function room() { return NEXUS ? Math.floor(window.innerHeight / 12) - 6 : 100; }
  function height(text) {
    var cols = Math.floor((window.innerWidth - (wide() ? 272 : 0)) / 8 * 0.75) - 2;
    return NEXUS ? Math.ceil((text.length + 8) / cols) : 1;
  }
  function insert(i, entry) {
    $('msgs').insertBefore(entry.el, entries[i] ? entries[i].el : null);
    entries.splice(i, 0, entry);
  }
  function remove(i) {
    $('msgs').removeChild(entries[i].el);
    entries.splice(i, 1);
  }
  // starts the day, when the message at this place is the first of it
  function startDay(i, at) {
    if (!entries[i] || entries[i].day !== dayOf(at)) insert(i, { el: el('div', 'day', dayName(at)), day: dayOf(at), rows: 2 });
  }
  function bubble(entry, older) {
    setClass(entry.el, 'msg' + (entry.own ? ' own' : '') + (!older || !older.m || older.m.from !== entry.m.from ? ' first' : ''));
  }
  function waiting() {
    var n = 0;
    while (entries[n] && entries[n].m && !entries[n].m.seq) n++;
    return n;
  }
  // a confirmed message goes under the ones still being sent, which stay at the bottom
  function place(m) {
    var i = m.seq ? waiting() : 0;
    startDay(i, m.at);
    var older = entries[i], own = m.from === me.id;
    var entry = { el: el('div'), m: m, own: own, day: dayOf(m.at), rows: height(m.text), meta: el('i', 'meta', clock(m.at)) };
    bubble(entry, older);
    if (convs[open].group && !own && (!older.m || older.m.from !== m.from)) entry.el.appendChild(el('b', 'from ' + hue(m.from), nameOf(m.from)));
    add(entry.el, [el('span', '', m.text), entry.meta]);
    insert(i, entry);
    if (i) bubble(entries[i - 1], entry);
  }
  function pendingOf(cid) {
    return entries.filter(function (e) { return e.m && !e.m.seq && e.m.cid === cid; })[0];
  }
  function clearMsgs() {
    shown = null; entries = []; upto = 0;
    $('msgs').textContent = '';
  }
  // brings the drawn conversation up to date, touching only what is new
  function sync() {
    var fresh = msgs.filter(function (m) { return m.conv === open && m.seq > upto; }), unread = [];
    if (shown !== open) {
      clearMsgs();
      shown = open;
      unread = unreadIn(open);
      fresh = msgs.filter(function (m) { return m.conv === open; }).slice(-room());
    }
    fresh.forEach(function (m) {
      var entry = m.cid && pendingOf(m.cid);
      if (unread.length && m === unread[0]) {
        startDay(0, m.at);
        insert(0, { el: el('div', 'day new', T('unread', { n: unread.length })), day: dayOf(m.at), rows: 2 });
      }
      if (entry) entry.m = m; else place(m);
      upto = m.seq;
    });
    var queued = outbox.filter(function (o) { return o.to === open; });
    for (var i = entries.length - 1; i >= 0; i--) {
      var m = entries[i].m;
      if (m && !m.seq && !queued.some(function (o) { return o.cid === m.cid; })) remove(i);
    }
    queued.forEach(function (o) {
      if (!pendingOf(o.cid)) place({ conv: open, from: me.id, text: o.text, cid: o.cid, at: Date.now() });
    });
    entries.forEach(function (e) {
      if (!e.own) return;
      var state = mark(e.m);
      if (e.state === state) return;
      e.state = state;
      e.meta.className = 'meta ' + state;
      e.meta.textContent = clock(e.m.at) + ' ' + TICK[state];
      e.meta.title = T(state);
    });
    var used = 0, keep = 0;
    while (keep < entries.length && used < room()) used += entries[keep++].rows;
    while (entries.length > keep) remove(entries.length - 1);
  }
  function drawSub() {
    var c = open && convs[open];
    if (!c) return;
    setText($('sub'), typing ? T('typing', { name: typing }) : !c.group ? T(isOn(open) ? 'online' : 'offline')
      : c.members ? T('members', { n: c.members }) : T('group'));
  }
  function drawChat() {
    var c = open && convs[open];
    setClass($('chat'), c ? '' : 'none');
    if (!c) return clearMsgs();
    $('ring').style.display = c.group ? 'none' : 'block';
    setText($('title'), c.name);
    face($('face'), open, c.name);
    drawSub();
    sync();
    var m = lastOf(open);
    if (m && m.seq > c.mine && (view === 'chat' || wide() && view === 'list')) {
      c.mine = m.seq;
      send({ t: 'read', conv: open, seq: m.seq });
    }
  }
  function draw() { drawChat(); drawList(); }
  function openChat(id) {
    if (!convs[id]) convs[id] = { id: id, name: nameOf(id), group: false, got: 0, read: 0, mine: 0 };
    open = id;
    typing = null;
    show('chat');
    draw();
  }
  // one message in flight at a time: keeps the order, and the same cid comes back until the server confirms
  function pump() {
    if (!ready || flying || !outbox.length) return;
    flying = true;
    send({ t: 'send', cid: outbox[0].cid, to: outbox[0].to, text: outbox[0].text });
  }
  function keep(m) {
    if (!convs[m.conv]) convs[m.conv] = { id: m.conv, name: nameOf(m.conv), group: false, got: 0, read: 0, mine: 0 };
    if (m.seq <= last) return;
    last = m.seq;
    msgs.push(m);
    if (msgs.length > 300) msgs.shift();
    if (m.cid && outbox.length && outbox[0].cid === m.cid) { outbox.shift(); flying = false; }
  }

  // ===== call =====
  var audio;
  function beep(frequency, wait) {
    var o = audio.createOscillator(), at = audio.currentTime + wait;
    o.frequency.value = frequency;
    o.connect(audio.destination);
    o.start(at);
    o.stop(at + 0.2);
  }
  function ring() {
    // the browser only lets sound out after a tap on the page; the screen flashes anyway
    if (window.AudioContext) {
      audio = audio || new AudioContext();
      beep(740, 0);
      beep(587, 0.25);
    }
    $('who').className = $('who').className ? '' : 'flash';
  }
  function startCall(who, state) {
    clearInterval(ringTimer);
    call = { name: who, state: state };
    face($('caller'), who, who, 'big');
    // in a live call the room goes to the text
    $('caller').style.display = state === 'talk' ? 'none' : 'block';
    $('who').className = '';
    $('who').textContent = state === 'ring' ? T('is_calling', { who: who }) : state === 'calling' ? T('calling', { who: who }) : T('live_with', { who: who });
    $('ringing').style.display = state === 'ring' ? 'block' : 'none';
    $('live').style.display = state === 'talk' ? 'flex' : 'none';
    $('hang').style.display = state === 'ring' ? 'none' : 'inline';
    $('lines').textContent = '';
    $('draft').textContent = $('mine').value = '';
    if (state !== 'talk') { ring(); ringTimer = setInterval(ring, 2000); }
    show('call');
  }
  function endCall(why) {
    clearInterval(ringTimer);
    if (call) { call = null; show(open ? 'chat' : 'list'); draw(); }
    status(T('call_ended', { why: T(why) }));
    statusTimer = setTimeout(function () { if (ready) status(); }, 3000);
  }
  function addLine(mine, who, text) {
    var box = $('lines');
    box.insertBefore(el('div', mine ? 'msg own first' : 'msg first', who + ': ' + text), box.firstChild);
    while (box.children.length > Math.max(3, Math.floor(window.innerHeight / 12) - 8)) box.removeChild(box.lastChild);
  }

  var on = {
    // new link (maybe from another person): nothing from before survives
    auth: function (m) {
      // with the game ticket, the browser asks and signs in; without it, the code stays
      var socket = ws;
      if (window.nexus && m.challenge) window.nexus.ticket(m.challenge).then(function (ticket) {
        if (ws === socket && !me) { approved = true; send({ t: 'ticket', ticket: ticket, after: 0 }); }
      }).catch(function () {});
      token = me = open = null; ready = flying = false;
      convs = {}; msgs = []; outbox = []; people = []; last = 0;
      items = {}; order = []; page = 0; $('convs').textContent = ''; $('more').style.display = 'none'; drawChat();
      status(); show('auth');
    },
    ready: function (m) {
      ready = true; delay = 1000; flying = false;
      me = m.me; people = m.people; token = m.token || null;
      if (token) localStorage.setItem('zap', token); else localStorage.removeItem('zap');
      m.convs.forEach(function (c) { convs[c.id] = c; });
      m.msgs.forEach(keep);
      if (m.msgs.length) send({ t: 'got', seq: last });
      status();
      if (view === 'auth') show(open ? 'chat' : 'list');
      draw();
      // approved, the browser now checks connections: the next one signs in without a secret
      if (approved && !m.verified && !upgraded) { upgraded = true; ws.close(); return; }
      pump();
    },
    msg: function (m) {
      keep(m.m);
      send({ t: 'got', seq: m.m.seq });
      if (m.m.conv === open) typing = null;
      draw();
    },
    ack: function (m) {
      if (outbox.length && outbox[0].cid === m.cid) outbox.shift();
      flying = false;
      draw();
      pump();
    },
    conv: function (m) { convs[m.conv.id] = m.conv; draw(); },
    made: function (m) { openChat(m.conv); },
    people: function (m) { people = m.people; drawList(); drawSub(); },
    typing: function (m) {
      if (m.conv !== open) return;
      typing = nameOf(m.from);
      drawSub();
      clearTimeout(typingTimer);
      typingTimer = setTimeout(function () { typing = null; drawSub(); }, 2500);
    },
    ring: function (m) { if (!call) startCall(m.name, 'ring'); },
    calling: function (m) { startCall(m.name, 'calling'); },
    talk: function (m) { startCall(m.name, 'talk'); },
    draft: function (m) {
      if (!call) return;
      var who = m.mine ? me.name : call.name;
      if (m.line) addLine(m.mine, who, m.text);
      if (!m.mine) $('draft').textContent = m.line || !m.text ? '' : who + ': ' + m.text;
    },
    end: function (m) { endCall(m.why); },
    error: function (m) {
      // a passing refusal: the message stays in the queue and comes back with the same cid
      if (m.cid && (m.code === 'rate' || m.code === 'disk')) setTimeout(function () { flying = false; pump(); }, 2000);
      else if (m.cid && outbox.length && outbox[0].cid === m.cid) { outbox.shift(); flying = false; draw(); pump(); }
      status(TEXT[lang]['err_' + m.code] ? T('err_' + m.code) : m.code);
    },
  };

  function connect() {
    ws = new WebSocket('ws://' + location.host + '/');
    ws.onopen = function () { send({ t: 'hello', token: token || undefined, after: last }); };
    ws.onmessage = function (e) {
      var m = JSON.parse(e.data);
      if (on[m.t]) on[m.t](m);
    };
    ws.onclose = function () {
      ready = false;
      if (call) endCall('conn_dropped');
      status(T('reconnecting'));
      setTimeout(connect, delay);
      delay = Math.min(delay * 2, 8000);
    };
  }

  function submit(id, f) { $(id).addEventListener('submit', function (e) { e.preventDefault(); f(); }); }
  submit('link', function () { send({ t: 'link', code: $('code').value, after: last }); $('code').value = ''; });
  submit('write', function () {
    var text = $('text').value.trim();
    if (!text || !open) return;
    outbox.push({ cid: run + '-' + (++serial), to: open, text: text });
    $('text').value = '';
    drawChat();
    pump();
  });
  $('text').addEventListener('input', function () {
    if (open && Date.now() - typingAt > 2000) { typingAt = Date.now(); send({ t: 'typing', to: open }); }
  });
  submit('say', function () { send({ t: 'draft', text: $('mine').value, line: true }); $('mine').value = ''; });
  $('mine').addEventListener('input', function () { send({ t: 'draft', text: $('mine').value }); });
  $('more').onclick = function () { page++; turn(); };
  $('back').onclick = function () { open = null; show('list'); draw(); };
  $('ring').onclick = function () { send({ t: 'call', to: open }); };
  $('accept').onclick = function () { clearInterval(ringTimer); send({ t: 'answer', ok: true }); };
  $('refuse').onclick = function () { send({ t: 'answer', ok: false }); endCall('declined'); };
  $('hang').onclick = function () { send({ t: 'hang' }); };
  function drawPicks() {
    $('picks').textContent = '';
    add($('picks'), people.map(function (p) {
      var d = add(el('div', picks[p.id] ? 'item sel' : 'item'), [el('div', 'av ' + hue(p.id), initial(p.name)), el('div', 'who', (picks[p.id] ? '[x] ' : '[ ] ') + p.name)]);
      d.onclick = function () { picks[p.id] = !picks[p.id]; drawPicks(); };
      return d;
    }));
  }
  $('newgroup').onclick = function () { picks = {}; $('gname').value = ''; drawPicks(); show('group'); };
  $('cancel').onclick = function () { show('list'); };
  submit('create', function () {
    var members = Object.keys(picks).filter(function (id) { return picks[id]; });
    if ($('gname').value.trim() && members.length) send({ t: 'group', name: $('gname').value, members: members });
  });
  translate();
  show(view);
  drawChat();
  if (window.WebSocket) connect(); else status(T('no_websocket'));
})();
