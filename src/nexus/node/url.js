'use strict';
const querystring = require('querystring');
const path = require('path');

// URLSearchParams follows application/x-www-form-urlencoded: space becomes +
const enc = s => encodeURIComponent(s).replace(/%20/g, '+').replace(/[!'()~]/g, c => '%' + c.charCodeAt(0).toString(16).toUpperCase());
const dec = s => querystring.unescape(s.replace(/\+/g, ' '));

class URLSearchParams {
  constructor(init = '') {
    this._list = [];
    this._url = null;
    if (typeof init === 'string') this._parse(init);
    else if (typeof init[Symbol.iterator] === 'function') for (const [k, v] of init) this.append(k, v);
    else for (const k of Object.keys(init)) this.append(k, init[k]);
  }
  _parse(s) {
    this._list = [];
    for (const part of s.replace(/^\?/, '').split('&')) {
      if (!part) continue;
      const i = part.indexOf('=');
      this._list.push(i < 0 ? [dec(part), ''] : [dec(part.slice(0, i)), dec(part.slice(i + 1))]);
    }
  }
  _changed() {
    if (this._url) this._url._search = this._list.length ? '?' + this : '';
  }
  get(k) { const e = this._list.find(e => e[0] === String(k)); return e ? e[1] : null; }
  getAll(k) { return this._list.filter(e => e[0] === String(k)).map(e => e[1]); }
  has(k) { return this._list.some(e => e[0] === String(k)); }
  append(k, v) { this._list.push([String(k), String(v)]); this._changed(); }
  delete(k) { this._list = this._list.filter(e => e[0] !== String(k)); this._changed(); }
  set(k, v) {
    k = String(k);
    const i = this._list.findIndex(e => e[0] === k);
    this._list = this._list.filter((e, j) => j <= i || e[0] !== k);
    if (i < 0) this._list.push([k, String(v)]);
    else this._list[i] = [k, String(v)];
    this._changed();
  }
  sort() { this._list.sort((a, b) => a[0] < b[0] ? -1 : a[0] > b[0] ? 1 : 0); this._changed(); }
  forEach(f, self) { for (const [k, v] of this._list) f.call(self, v, k, this); }
  *entries() { for (const [k, v] of this._list) yield [k, v]; }
  *keys() { for (const e of this._list) yield e[0]; }
  *values() { for (const e of this._list) yield e[1]; }
  [Symbol.iterator]() { return this.entries(); }
  toString() { return this._list.map(([k, v]) => enc(k) + '=' + enc(v)).join('&'); }
}

const special = { 'http:': '80', 'https:': '443', 'ws:': '80', 'wss:': '443', 'ftp:': '21', 'file:': '' };
const invalid = input => {
  const e = new TypeError('Invalid URL');
  e.code = 'ERR_INVALID_URL';
  e.input = input;
  return e;
};
const encodePath = s => encodeURI(s).replace(/%25([0-9A-Fa-f]{2})/g, '%$1').replace(/%5B/g, '[').replace(/%5D/g, ']');
function split(s) {
  const m = /^([a-zA-Z][a-zA-Z0-9+.-]*:)?(\/\/([^/?#]*))?([^?#]*)(\?[^#]*)?(#[\s\S]*)?$/.exec(s);
  return { protocol: m[1] && m[1].toLowerCase(), authority: m[3], pathname: m[4], search: m[5] || '', hash: m[6] || '' };
}

class URL {
  constructor(input, base) {
    const s = String(input).trim();
    let u = split(s);
    if (!u.protocol) {
      if (base === undefined) throw invalid(s);
      const b = new URL(base);
      const same = (authority, pathname, search) => ({ protocol: b.protocol, authority, pathname, search, hash: u.hash });
      const auth = (b.username ? b.username + (b.password && ':' + b.password) + '@' : '') + b.host;
      if (u.authority !== undefined) u.protocol = b.protocol;
      else if (!u.pathname) u = same(auth, b.pathname, u.search || b.search);
      else if (u.pathname[0] === '/') u = same(auth, u.pathname, u.search);
      else u = same(auth, b.pathname.slice(0, b.pathname.lastIndexOf('/') + 1) + u.pathname, u.search);
    }
    this.protocol = u.protocol;
    const net = u.protocol in special;
    let authority = u.authority || '';
    const at = authority.lastIndexOf('@');
    const login = at < 0 ? '' : authority.slice(0, at);
    authority = authority.slice(at + 1);
    [this.username, this.password = ''] = login.split(':');
    const m = /^(\[[^\]]*\]|[^:]*)(?::(\d*))?$/.exec(authority);
    if (!m || (net && u.protocol !== 'file:' && !m[1]) || +m[2] > 65535) throw invalid(s);
    this.hostname = m[1].toLowerCase();
    this.port = !m[2] || m[2] === special[u.protocol] ? '' : String(+m[2]);
    let p = u.pathname;
    if (net) {
      const trail = /\/(\.{1,2})?$/.test(p);
      p = path.join('/', p);
      if (trail && p[p.length - 1] !== '/') p += '/';
    }
    this.pathname = encodePath(p);
    this._search = u.search === '?' ? '' : encodePath(u.search);
    this.hash = u.hash === '#' ? '' : encodePath(u.hash);
    this.searchParams = new URLSearchParams(this._search);
    this.searchParams._url = this;
  }
  get search() { return this._search; }
  set search(v) {
    v = String(v).replace(/^\?/, '');
    this._search = v && '?' + encodePath(v);
    this.searchParams._parse(v);
  }
  get host() { return this.hostname + (this.port && ':' + this.port); }
  get origin() { return this.protocol in special && this.protocol !== 'file:' ? this.protocol + '//' + this.host : 'null'; }
  get href() {
    const login = this.username ? this.username + (this.password && ':' + this.password) + '@' : '';
    const auth = this.host || this.protocol === 'file:' ? '//' + login + this.host : '';
    return this.protocol + auth + this.pathname + this.search + this.hash;
  }
  toString() { return this.href; }
  toJSON() { return this.href; }
}

// legacy url.parse: accepts a path without a protocol
function parse(s, parseQuery) {
  const u = split(String(s));
  const host = u.authority === undefined ? null : u.authority.slice(u.authority.lastIndexOf('@') + 1).toLowerCase();
  const m = host === null ? null : /^(\[[^\]]*\]|[^:]*)(?::(\d*))?$/.exec(host);
  const query = u.search.slice(1);
  const pathname = u.pathname || (host === null ? null : '/');
  return {
    protocol: u.protocol || null, host, hostname: m ? m[1] : null, port: m && m[2] || null,
    pathname, search: u.search || null, hash: u.hash || null,
    query: parseQuery ? querystring.parse(query) : query || null,
    path: (pathname || '') + u.search, href: String(s),
  };
}
const fileURLToPath = u => decodeURIComponent(String(u).replace(/^file:\/\//, ''));
const pathToFileURL = p => new URL('file://' + encodePath(path.resolve(p)));

module.exports = { URL, URLSearchParams, parse, fileURLToPath, pathToFileURL, resolve: (a, b) => new URL(b, new URL(a, 'resolve://')).href.replace(/^resolve:\/\//, '') };
