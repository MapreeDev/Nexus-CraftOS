'use strict';
function normalizeParts(parts, absolute) {
  const out = [];
  for (const p of parts) {
    if (p === '' || p === '.') continue;
    if (p !== '..') out.push(p);
    else if (out.length && out[out.length - 1] !== '..') out.pop();
    else if (!absolute) out.push('..');
  }
  return out;
}
function check(p) {
  if (typeof p !== 'string') throw new TypeError('The "path" argument must be of type string');
  return p;
}
function normalize(p) {
  if (check(p) === '') return '.';
  const abs = p[0] === '/', trail = p[p.length - 1] === '/';
  let s = normalizeParts(p.split('/'), abs).join('/');
  if (!s && !abs) s = '.';
  if (s && trail) s += '/';
  return (abs ? '/' : '') + s;
}
function join(...parts) {
  const s = parts.filter(p => check(p) !== '').join('/');
  return s ? normalize(s) : '.';
}
function resolve(...parts) {
  let s = '';
  for (let i = parts.length - 1; i >= 0 && s[0] !== '/'; i--) {
    if (check(parts[i]) !== '') s = parts[i] + (s ? '/' + s : '');
  }
  if (s[0] !== '/') s = native.cwd() + (s ? '/' + s : '');
  return '/' + normalizeParts(s.split('/'), true).join('/');
}
const trim = p => check(p).length > 1 ? p.replace(/\/+$/, '') || '/' : p;
function dirname(p) {
  p = trim(p);
  const i = p.lastIndexOf('/');
  return i < 0 ? '.' : i === 0 ? '/' : p.slice(0, i);
}
function basename(p, ext) {
  p = trim(p);
  const b = p.slice(p.lastIndexOf('/') + 1);
  return ext && b !== ext && b.endsWith(ext) ? b.slice(0, -ext.length) : b;
}
function extname(p) {
  const b = basename(p), i = b.lastIndexOf('.');
  return i > 0 && b !== '..' ? b.slice(i) : '';
}
function relative(from, to) {
  const a = resolve(from).split('/').filter(Boolean), b = resolve(to).split('/').filter(Boolean);
  let i = 0;
  while (i < a.length && a[i] === b[i]) i++;
  return a.slice(i).map(() => '..').concat(b.slice(i)).join('/');
}
function parse(p) {
  const root = check(p)[0] === '/' ? '/' : '';
  const base = basename(p), ext = extname(p);
  const d = dirname(p);
  return { root, dir: d === '.' && p.indexOf('/') < 0 ? '' : d, base, ext, name: ext ? base.slice(0, -ext.length) : base };
}
function format(o) {
  const dir = o.dir || o.root || '';
  const base = o.base || (o.name || '') + (o.ext || '');
  return !dir ? base : dir === o.root ? dir + base : dir + '/' + base;
}
const path = { normalize, join, resolve, dirname, basename, extname, relative, parse, format, isAbsolute: p => check(p)[0] === '/', sep: '/', delimiter: ':' };
path.posix = path;
module.exports = path;
