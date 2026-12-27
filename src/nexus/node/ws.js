'use strict';
// o formato do pacote ws (MIT, https://github.com/websockets/ws) sobre o WebSocket padrao e net.lua
const EventEmitter = require('events');
const { Buffer } = require('buffer');
const http = require('http');
const Standard = globalThis.WebSocket;

const payload = data => typeof data === 'string' ? Buffer.from(data) : Buffer.from(data);

// cliente: mesma conexao, eventos no formato do Node
class WebSocket extends EventEmitter {
  constructor(url, protocols) {
    super();
    if (url === null) return;
    const ws = this._ws = new Standard(url, protocols);
    ws.binaryType = 'arraybuffer';
    ws.onopen = () => { this.protocol = ws.protocol; this.emit('open'); };
    ws.onmessage = e => this.emit('message', payload(e.data), typeof e.data !== 'string');
    ws.onerror = e => this.emit('error', new Error(e.message));
    ws.onclose = e => this.emit('close', e.code, Buffer.from(e.reason));
  }
  get readyState() { return this._ws.readyState; }
  send(data, options, cb) {
    if (typeof options === 'function') { cb = options; options = {}; }
    const binary = options && options.binary !== undefined ? options.binary : typeof data !== 'string';
    let error;
    try {
      if (this.readyState !== 1) throw new Error('WebSocket is not open: readyState ' + this.readyState);
      this._ws.send(binary ? payload(data) : String(data));
    } catch (e) { error = e; }
    if (cb) process.nextTick(cb, error);
    else if (error) throw error;
  }
  close(code, reason) { this._ws.close(code, reason); }
  terminate() { this._ws.close(); }
}

// lado do servidor: a conexao ja vem aberta
class Peer extends WebSocket {
  constructor() {
    super(null);
    this._state = 1;
    this.protocol = '';
  }
  get readyState() { return this._state; }
  send(data, options, cb) {
    if (typeof options === 'function') { cb = options; options = {}; }
    const binary = options && options.binary !== undefined ? options.binary : typeof data !== 'string';
    const ok = this._state === 1 && this._conn.send(binary ? payload(data) : String(data), binary);
    const error = ok ? undefined : new Error('WebSocket is not open: readyState ' + this._state);
    if (cb) process.nextTick(cb, error);
    else if (error) throw error;
  }
  close(code, reason) {
    if (this._state >= 2) return;
    this._state = 2;
    this._conn.close(code, reason);
  }
}

class WebSocketServer extends EventEmitter {
  constructor(options, cb) {
    super();
    this.options = options || {};
    this.clients = new Set();
    this._closed = false;
    let server = this.options.server;
    if (!server) {
      if (!this.options.port) throw new TypeError('One and only one of the "port" or "server" options must be specified');
      server = this._own = http.createServer((req, res) => { res.writeHead(426); res.end('Upgrade Required'); });
      server.on('error', e => this.emit('error', e));
    }
    this._server = server;
    const attach = () => {
      if (this._closed) return;
      native.upgrade(server.address().port, (conn, path, headers, from) => this._accept(conn, path, headers, from));
      this.emit('listening');
    };
    server.on('listening', attach);
    if (server.listening) attach();
    if (this._own) server.listen(this.options.port, cb);
    else if (cb) this.once('listening', cb);
  }
  _accept(conn, path, headers, from) {
    if (this.options.path && path.split('?')[0] !== this.options.path) return false;
    const ws = new Peer();
    ws._conn = conn;
    conn.on({
      message: (data, binary) => { if (ws._state === 1) ws.emit('message', payload(binary ? data.buffer : data), binary); },
      error: message => { if (ws.listenerCount('error')) ws.emit('error', new Error(message)); },
      close: (code, reason) => {
        ws._state = 3;
        this.clients.delete(ws);
        ws.emit('close', code, Buffer.from(reason));
      },
    });
    this.clients.add(ws);
    const req = new http.IncomingMessage(headers, null);
    Object.assign(req, { method: 'GET', url: path, socket: { remoteAddress: from } });
    process.nextTick(() => this.emit('connection', ws, req));
    return true;
  }
  address() { return this._server.address(); }
  close(cb) {
    this._closed = true;
    for (const ws of this.clients) ws.close(1001);
    if (this._own) this._own.close();
    process.nextTick(() => {
      this.emit('close');
      if (cb) cb();
    });
  }
}

WebSocket.WebSocketServer = WebSocket.Server = WebSocketServer;
WebSocket.WebSocket = WebSocket;
['CONNECTING', 'OPEN', 'CLOSING', 'CLOSED'].forEach((name, i) => { WebSocket[name] = WebSocket.prototype[name] = i; });
module.exports = WebSocket;
