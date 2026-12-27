'use strict';
// server and client in the shape of Node's http (behaviour of lib/_http_server.js, MIT);
// the transport is the game network or the CraftOS http
const EventEmitter = require('events');
const { Buffer } = require('buffer');
const { URL } = require('url');

const STATUS_CODES = {
  101: 'Switching Protocols', 200: 'OK', 201: 'Created', 202: 'Accepted', 204: 'No Content', 301: 'Moved Permanently', 302: 'Found', 303: 'See Other',
  304: 'Not Modified', 307: 'Temporary Redirect', 308: 'Permanent Redirect', 400: 'Bad Request', 401: 'Unauthorized',
  403: 'Forbidden', 404: 'Not Found', 405: 'Method Not Allowed', 409: 'Conflict', 413: 'Payload Too Large', 426: 'Upgrade Required',
  429: 'Too Many Requests', 500: 'Internal Server Error', 501: 'Not Implemented', 502: 'Bad Gateway', 503: 'Service Unavailable',
};
const fail = (code, message) => Object.assign(new Error(message), { code });
const toBytes = (chunk, enc) => typeof chunk === 'string' ? Buffer.from(chunk, enc) : chunk;
const redirects = s => s === 301 || s === 302 || s === 303 || s === 307 || s === 308;

// body that arrives whole, delivered as 'data' + 'end' when someone listens
class IncomingMessage extends EventEmitter {
  constructor(headers, body) {
    super();
    this.headers = headers;
    this.httpVersion = '1.1';
    this.complete = true;
    this.readableEnded = false;
    this._body = body;
    this._enc = null;
    this._flowing = false;
  }
  setEncoding(enc) { this._enc = enc || 'utf8'; return this; }
  on(name, f) {
    super.on(name, f);
    if (name === 'data' || name === 'end') this.resume();
    return this;
  }
  addListener(name, f) { return this.on(name, f); }
  _take() {
    const b = this._body;
    this._body = null;
    if (!b || !b.length) return null;
    const chunk = Buffer.from(b.buffer);
    return this._enc ? chunk.toString(this._enc) : chunk;
  }
  resume() {
    if (this._flowing) return this;
    this._flowing = true;
    process.nextTick(() => {
      const chunk = this._take();
      if (chunk !== null) this.emit('data', chunk);
      this.readableEnded = true;
      this.emit('end');
    });
    return this;
  }
  async *[Symbol.asyncIterator]() {
    this._flowing = true;
    const chunk = this._take();
    if (chunk !== null) yield chunk;
  }
}

// headers stored by lowercase name
class Outgoing extends EventEmitter {
  constructor() {
    super();
    this._headers = {};
    this._chunks = [];
    this.headersSent = false;
    this.writableEnded = this.finished = false;
  }
  setHeader(name, v) {
    if (this.headersSent) throw fail('ERR_HTTP_HEADERS_SENT', 'Cannot set headers after they are sent to the client');
    this._headers[String(name).toLowerCase()] = v;
    return this;
  }
  getHeader(name) { return this._headers[String(name).toLowerCase()]; }
  hasHeader(name) { return String(name).toLowerCase() in this._headers; }
  removeHeader(name) { delete this._headers[String(name).toLowerCase()]; }
  getHeaders() { return Object.assign({}, this._headers); }
  getHeaderNames() { return Object.keys(this._headers); }
  write(chunk, enc, cb) {
    if (this.writableEnded) {
      process.nextTick(() => this.emit('error', fail('ERR_STREAM_WRITE_AFTER_END', 'write after end')));
      return false;
    }
    this.headersSent = true;
    this._chunks.push(toBytes(chunk, typeof enc === 'string' ? enc : undefined));
    const f = typeof enc === 'function' ? enc : cb;
    if (f) process.nextTick(f);
    return true;
  }
  end(chunk, enc, cb) {
    if (typeof chunk === 'function') { cb = chunk; chunk = undefined; }
    else if (typeof enc === 'function') { cb = enc; enc = undefined; }
    if (this.writableEnded) return this;
    if (chunk !== undefined && chunk !== null) this.write(chunk, enc);
    this.writableEnded = this.finished = true;
    this.headersSent = true;
    if (cb) this.once('finish', cb);
    this._send(Buffer.concat(this._chunks));
    return this;
  }
  _flat() {
    const out = {};
    for (const k of Object.keys(this._headers)) out[k] = [].concat(this._headers[k]).join(', ');
    return out;
  }
}

class ServerResponse extends Outgoing {
  constructor(req, reply) {
    super();
    this.req = req;
    this.statusCode = 200;
    this.statusMessage = undefined;
    this._reply = reply;
  }
  writeHead(status, message, headers) {
    this.statusCode = status;
    if (typeof message === 'string') this.statusMessage = message;
    else headers = message;
    if (Array.isArray(headers)) for (let i = 0; i < headers.length; i += 2) this.setHeader(headers[i], headers[i + 1]);
    else if (headers) for (const k of Object.keys(headers)) this.setHeader(k, headers[k]);
    this.headersSent = true;
    return this;
  }
  _send(body) {
    if (!('content-length' in this._headers)) this._headers['content-length'] = body.length;
    this._reply(this.statusCode, this._flat(), this.req.method === 'HEAD' ? '' : body);
    process.nextTick(() => { this.emit('finish'); this.emit('close'); });
  }
}

class Server extends EventEmitter {
  constructor(options, handler) {
    super();
    if (typeof options === 'function') handler = options;
    if (handler) this.on('request', handler);
    this.listening = false;
    this._port = null;
    this._tunnel = null;
    this.publicUrl = undefined;
    this._onRequest = (method, url, headers, body, from, reply, player) => {
      const req = new IncomingMessage(headers, body);
      Object.assign(req, { method, url, socket: { remoteAddress: from, player } });
      req.connection = req.socket;
      this.emit('request', req, new ServerResponse(req, reply));
    };
  }
  listen(port, host, cb) {
    let options = {};
    if (typeof port === 'object' && port) { options = port; cb = host; port = options.port; }
    else if (typeof host === 'object' && host) options = host;
    else if (typeof port === 'function') { cb = port; port = 0; }
    const done = typeof cb === 'function' ? cb : typeof host === 'function' ? host : undefined;
    if (this.listening) throw fail('ERR_SERVER_ALREADY_LISTEN', 'Listen method has been called more than once without closing.');
    port = Number(port) || 0;
    if (!port) port = 49152 + Math.floor(Math.random() * 16000);
    const code = native.listen(port, this._onRequest);
    if (code) {
      const e = fail(code, 'listen ' + code + ': address already in use :::' + port);
      Object.assign(e, { errno: -98, syscall: 'listen', port });
      process.nextTick(() => this.emit('error', e));
      return this;
    }
    // public (outside the game) only with public: true written in the code
    if (options.public) {
      const tunnel = native.publish(port, this._onRequest);
      if (typeof tunnel === 'string') {
        native.unlisten(port);
        process.nextTick(() => this.emit('error', fail('ETUNNEL', tunnel)));
        return this;
      }
      this._tunnel = tunnel;
      this.publicUrl = tunnel.url;
    }
    this._port = port;
    this.listening = true;
    if (done) this.once('listening', done);
    const ready = () => process.nextTick(() => this.emit('listening'));
    if (options.name === undefined) ready();
    else this._register(String(options.name), ready);
    return this;
  }
  // listen({ name }): the name.local is part of the listen; if it fails, the server does not keep listening
  _register(name, ready) {
    native.dns('register', name, this._port, (code, why) => {
      if (!this.listening) return code || native.dns('down', this._port);
      if (!code) return ready();
      this.listening = false;
      native.unlisten(this._port);
      if (this._tunnel) this._tunnel.close();
      this.emit('error', Object.assign(new Error('listen ' + code + ': ' + why), { code, syscall: 'listen' }));
    });
  }
  address() {
    return this.listening ? { address: 'pc' + native.id(), family: 'IPv4', port: this._port } : null;
  }
  close(cb) {
    if (!this.listening) {
      if (cb) process.nextTick(cb, fail('ERR_SERVER_NOT_RUNNING', 'Server is not running.'));
      return this;
    }
    this.listening = false;
    native.unlisten(this._port);
    if (this._tunnel) this._tunnel.close();
    if (cb) this.once('close', cb);
    process.nextTick(() => this.emit('close'));
    return this;
  }
}

class ClientRequest extends Outgoing {
  constructor(defaults, input, options, cb) {
    super();
    if (typeof options === 'function') { cb = options; options = {}; }
    let o = {};
    if (typeof input === 'string' || input instanceof URL) {
      const u = new URL(input);
      o = { protocol: u.protocol, hostname: u.hostname, port: u.port, path: u.pathname + u.search, auth: u.username && u.username + ':' + u.password };
    } else if (typeof input === 'function') cb = input;
    else options = input;
    o = Object.assign({}, defaults, o, options);
    this.method = String(o.method || 'GET').toUpperCase();
    const host = o.hostname || o.host || 'localhost';
    this.path = o.path || '/';
    this._url = o.protocol + '//' + host + (o.port ? ':' + o.port : '') + this.path;
    for (const k of Object.keys(o.headers || {})) this.setHeader(k, o.headers[k]);
    if (o.auth) this.setHeader('authorization', 'Basic ' + Buffer.from(o.auth).toString('base64'));
    this.destroyed = false;
    this._timeout = o.timeout;
    this._timer = null;
    if (cb) this.once('response', cb);
  }
  setTimeout(ms, cb) {
    this._timeout = ms;
    if (cb) this.once('timeout', cb);
    return this;
  }
  destroy(error) {
    if (this.destroyed) return this;
    this.destroyed = true;
    clearTimeout(this._timer);
    if (this._cancel) this._cancel();
    const e = error || (!this.res && fail('ECONNRESET', 'socket hang up'));
    process.nextTick(() => {
      if (e) this.emit('error', e);
      this.emit('close');
    });
    return this;
  }
  abort() { this.destroy(); }
  _send(body) {
    if (this.destroyed) return;
    if (this._timeout) this._timer = setTimeout(() => this.emit('timeout'), this._timeout);
    this.emit('finish');
    // destroy() cancels the request so the process can finish
    this._cancel = native.request(this._url, this.method, this._flat(), body.length ? body : null, false, null, (code, status, headers, data) => {
      if (this.destroyed) return;
      clearTimeout(this._timer);
      if (code) return this.destroy(fail(code, code + ': ' + this._url));
      const res = this.res = new IncomingMessage(headers, data);
      Object.assign(res, { statusCode: status, statusMessage: STATUS_CODES[status] || '' });
      if (!this.emit('response', res)) res.resume();
    });
  }
}

const client = protocol => ({
  request: (input, options, cb) => new ClientRequest({ protocol }, input, options, cb),
  get(input, options, cb) {
    const req = this.request(input, options, cb);
    req.end();
    return req;
  },
});

class Headers {
  constructor(init) {
    this._map = {};
    if (init instanceof Headers) init = init._map;
    if (Array.isArray(init)) for (const [k, v] of init) this.append(k, v);
    else if (init) for (const k of Object.keys(init)) this.set(k, init[k]);
  }
  get(k) { const v = this._map[String(k).toLowerCase()]; return v === undefined ? null : v; }
  has(k) { return String(k).toLowerCase() in this._map; }
  set(k, v) { this._map[String(k).toLowerCase()] = String(v); }
  append(k, v) { this.set(k, this.has(k) ? this.get(k) + ', ' + v : v); }
  delete(k) { delete this._map[String(k).toLowerCase()]; }
  forEach(f, self) { for (const k of Object.keys(this._map)) f.call(self, this._map[k], k, this); }
  *entries() { for (const k of Object.keys(this._map)) yield [k, this._map[k]]; }
  *keys() { yield* Object.keys(this._map); }
  *values() { for (const k of Object.keys(this._map)) yield this._map[k]; }
  [Symbol.iterator]() { return this.entries(); }
}

class Response {
  constructor(url, status, headers, data, redirected) {
    this.url = url;
    this.status = status;
    this.statusText = STATUS_CODES[status] || '';
    this.ok = status >= 200 && status < 300;
    this.redirected = redirected;
    this.headers = new Headers(headers);
    this.bodyUsed = false;
    this._data = data;
  }
  async arrayBuffer() {
    if (this.bodyUsed) throw new TypeError('Body is unusable');
    this.bodyUsed = true;
    return this._data ? this._data.buffer : new ArrayBuffer(0);
  }
  async text() { return Buffer.from(await this.arrayBuffer()).toString(); }
  async json() { return JSON.parse(await this.text()); }
}

function fetch(input, init = {}) {
  return new Promise((resolve, reject) => {
    const first = new URL(input);
    const headers = new Headers(init.headers);
    let method = String(init.method || 'GET').toUpperCase(), body = init.body;
    if (body !== undefined && body !== null) {
      if (method === 'GET' || method === 'HEAD') throw new TypeError('Request with GET/HEAD method cannot have body.');
      if (!(body instanceof Uint8Array)) {
        const type = typeof body === 'string' ? 'text/plain' : 'application/x-www-form-urlencoded';
        body = String(body);
        if (!headers.has('content-type')) headers.set('content-type', type + ';charset=UTF-8');
      }
    }
    const follow = init.redirect !== 'manual';
    const go = (url, hops) => {
      native.request(url.href, method, headers._map, body, follow, null, (code, status, h, data) => {
        if (code) return reject(Object.assign(new TypeError('fetch failed'), { cause: fail(code, code + ': ' + url.href) }));
        // the CraftOS internet already follows; the game network follows here
        if (follow && redirects(status) && h.location) {
          if (hops >= 5) return reject(Object.assign(new TypeError('fetch failed'), { cause: new Error('redirect count exceeded') }));
          if (status === 303 || ((status === 301 || status === 302) && method === 'POST')) { method = 'GET'; body = undefined; }
          return go(new URL(h.location, url), hops + 1);
        }
        resolve(new Response(url.href, status, h, data, hops > 0));
      });
    };
    go(first, 0);
  });
}

const createServer = (options, handler) => new Server(options, handler);
const api = Object.assign({ createServer, Server, ServerResponse, IncomingMessage, ClientRequest, STATUS_CODES, Headers, Response, fetch }, client('http:'));
api.https = Object.assign({ STATUS_CODES }, client('https:'));
module.exports = api;
