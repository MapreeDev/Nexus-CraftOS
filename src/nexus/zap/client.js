(function () {
  var $ = function (id) { return document.getElementById(id); };
  var ws, me, token = localStorage.getItem('zap'), ready = false, delay = 1000;
  var convs = {}, people = [], msgs = [], last = 0;
  var approved = false, upgraded = false;
  var outbox = [], flying = false, serial = 0, run = Math.random().toString(36).slice(2, 8);
  var view = 'auth', open = null, picks = {}, typingAt = -1e9, typingTimer, call = null, ringTimer;
  var lang = /^pt/i.test(navigator.language || '') ? 'pt' : 'en';
  var TEXT = {
    en: {
      connecting: 'connecting...', auth_instructions: 'Open the screen of the Zap server computer and type the code shown there. If the browser asks, just approve.',
      enter: 'Enter', new_group: 'New group', back: 'Back', pick_chat: 'Pick a conversation', call: 'Call', message: 'Message', send: 'Send',
      group_name: 'Group name', create: 'Create', answer: 'Answer', decline: 'Decline', type_here: 'Type', hang_up: 'Hang up',
      err_badcode: 'wrong or expired code: reopen the server screen', err_full: 'server is full', err_disk: 'the server could not save',
      err_ticket: 'could not confirm who you are: use the code', err_to: 'invalid recipient', err_bad: 'message refused',
      err_rate: 'too fast: wait a moment', group: 'group', online: 'online', offline: 'offline', sending: 'sending', read: 'read',
      delivered: 'delivered', sent: 'sent', is_calling: '{who} is calling', calling: 'calling {who}...', live_with: 'Live with {who}',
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
      delivered: 'entregue', sent: 'enviado', is_calling: '{who} está chamando', calling: 'chamando {who}...', live_with: 'Ao vivo com {who}',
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
  function fill(box, list) { box.textContent = ''; list.forEach(function (c) { box.appendChild(c); }); }
  function send(o) { if (ws && ws.readyState === 1) ws.send(JSON.stringify(o)); }
  function status(s) { $('status').textContent = s || ''; $('status').style.display = s ? 'block' : 'none'; }
  function show(v) { view = v; document.body.className = v; }
  function cut(s, n) { return s.length > n ? s.slice(0, n - 1) + '~' : s; }
  function nameOf(id) {
    if (me && id === me.id) return me.name;
    var p = people.filter(function (x) { return x.id === id; })[0];
    return p ? p.name : '?';
  }

  // ===== list =====
  function lastOf(id) {
    for (var i = msgs.length - 1; i >= 0; i--) if (msgs[i].conv === id) return msgs[i];
  }
  function item(id, name, info) {
    var m = lastOf(id), c = convs[id], d = el('div', 'item');
    var unread = msgs.filter(function (x) { return x.conv === id && x.from !== me.id && c && x.seq > c.mine; }).length;
    d.appendChild(el('span', '', cut(name, 18) + ' '));
    if (unread) d.appendChild(el('b', '', '(' + unread + ') '));
    d.appendChild(el('span', 'dim', info));
    d.appendChild(el('div', 'dim', m ? cut((m.conv[0] === 'g' || m.from === me.id ? nameOf(m.from) + ': ' : '') + m.text, 28) : ' '));
    d.onclick = function () { openChat(id); };
    return { at: m ? m.seq : 0, el: d };
  }
  function drawList() {
    if (!me) return;
    var rows = Object.keys(convs).filter(function (id) { return convs[id].group; })
      .map(function (id) { return item(id, convs[id].name, T('group')); })
      .concat(people.map(function (p) { return item(p.id, p.name, T(p.on ? 'online' : 'offline')); }));
    rows.sort(function (a, b) { return b.at - a.at; });
    fill($('convs'), rows.map(function (r) { return r.el; }));
    $('me').textContent = me.name;
  }

  // ===== conversation =====
  function mark(m) {
    if (!m.seq) return 'sending';
    var c = convs[m.conv];
    return m.seq <= c.read ? 'read' : m.seq <= c.got ? 'delivered' : 'sent';
  }
  function row(m) {
    var own = m.from === me.id, d = el('div', own ? 'msg own' : 'msg');
    if (!own) d.appendChild(el('b', '', nameOf(m.from) + ': '));
    d.appendChild(el('span', '', m.text));
    if (own) d.appendChild(el('i', '', ' ' + T(mark(m))));
    return d;
  }
  // only the end of the history that fits on screen: redrawing in the game is slow, and the input must stay visible
  function tail(list) {
    var wide = window.innerWidth >= 700, cols = Math.floor((window.innerWidth - (wide ? 240 : 0)) / 8) - 2;
    var room = Math.floor(window.innerHeight / 12) - 6, from = list.length;
    while (from > 0) {
      var m = list[from - 1], size = Math.ceil((m.text.length + 12) / cols);
      if (size > room && from < list.length) break;
      room -= size;
      from--;
    }
    return list.slice(from);
  }
  function drawChat() {
    var c = open && convs[open];
    $('write').style.display = c ? 'block' : 'none';
    $('ring').style.display = c && !c.group ? 'inline' : 'none';
    $('title').textContent = c ? c.name : T('pick_chat');
    if (!c) return fill($('msgs'), []);
    var list = msgs.filter(function (m) { return m.conv === open; }).concat(outbox.filter(function (o) { return o.to === open; })
      .map(function (o) { return { conv: o.to, from: me.id, text: o.text }; }));
    fill($('msgs'), tail(list).map(row));
    var m = lastOf(open);
    if (m && m.seq > c.mine && (view === 'chat' || window.innerWidth >= 700 && view === 'list')) {
      c.mine = m.seq;
      send({ t: 'read', conv: open, seq: m.seq });
    }
  }
  function draw() { drawChat(); drawList(); }
  function openChat(id) {
    if (!convs[id]) convs[id] = { id: id, name: nameOf(id), group: false, got: 0, read: 0, mine: 0 };
    open = id;
    $('typing').textContent = '';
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
    $('who').className = $('who').className === 'bar' ? 'bar flash' : 'bar';
  }
  function startCall(who, state) {
    clearInterval(ringTimer);
    call = { name: who, state: state };
    $('who').className = 'bar';
    $('who').textContent = state === 'ring' ? T('is_calling', { who: who }) : state === 'calling' ? T('calling', { who: who }) : T('live_with', { who: who });
    $('ringing').style.display = state === 'ring' ? 'block' : 'none';
    $('live').style.display = state === 'talk' ? 'block' : 'none';
    $('hang').style.display = state === 'ring' ? 'none' : 'inline';
    fill($('lines'), []);
    $('draft').textContent = $('mine').value = '';
    if (state !== 'talk') { ring(); ringTimer = setInterval(ring, 2000); }
    show('call');
  }
  function endCall(why) {
    clearInterval(ringTimer);
    if (call) { call = null; show(open ? 'chat' : 'list'); draw(); }
    status(T('call_ended', { why: T(why) }));
    setTimeout(function () { if (ready) status(); }, 3000);
  }
  function addLine(who, text) {
    var box = $('lines');
    box.appendChild(el('div', 'msg', who + ': ' + text));
    while (box.children.length > Math.max(3, Math.floor(window.innerHeight / 12) - 8)) box.removeChild(box.firstChild);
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
      fill($('convs'), []); drawChat();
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
      if (m.m.conv === open) $('typing').textContent = '';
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
    people: function (m) { people = m.people; drawList(); },
    typing: function (m) {
      if (m.conv !== open) return;
      $('typing').textContent = T('typing', { name: nameOf(m.from) });
      clearTimeout(typingTimer);
      typingTimer = setTimeout(function () { $('typing').textContent = ''; }, 2500);
    },
    ring: function (m) { if (!call) startCall(m.name, 'ring'); },
    calling: function (m) { startCall(m.name, 'calling'); },
    talk: function (m) { startCall(m.name, 'talk'); },
    draft: function (m) {
      if (!call) return;
      var who = m.mine ? me.name : call.name;
      if (m.line) addLine(who, m.text);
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
  $('back').onclick = function () { open = null; show('list'); draw(); };
  $('ring').onclick = function () { send({ t: 'call', to: open }); };
  $('accept').onclick = function () { clearInterval(ringTimer); send({ t: 'answer', ok: true }); };
  $('refuse').onclick = function () { send({ t: 'answer', ok: false }); endCall('declined'); };
  $('hang').onclick = function () { send({ t: 'hang' }); };
  function drawPicks() {
    fill($('picks'), people.map(function (p) {
      var d = el('div', 'item', (picks[p.id] ? '[x] ' : '[ ] ') + p.name);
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
  drawChat();
  if (window.WebSocket) connect(); else status(T('no_websocket'));
})();
