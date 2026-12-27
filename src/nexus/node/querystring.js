'use strict';
function unescape(s) {
  try { return decodeURIComponent(s); } catch (e) { return s; }
}
const escape = s => encodeURIComponent(s);
function parse(s, sep = '&', eq = '=') {
  const out = Object.create(null);
  for (const part of String(s || '').split(sep)) {
    if (!part) continue;
    const i = part.indexOf(eq);
    const decode = x => unescape(x.replace(/\+/g, ' '));
    const k = decode(i < 0 ? part : part.slice(0, i)), v = i < 0 ? '' : decode(part.slice(i + eq.length));
    if (!(k in out)) out[k] = v;
    else if (Array.isArray(out[k])) out[k].push(v);
    else out[k] = [out[k], v];
  }
  return out;
}
function stringify(o, sep = '&', eq = '=') {
  const one = v => v === undefined || v === null || typeof v === 'object' ? '' : escape(String(v));
  return Object.keys(o || {}).map(k => {
    const v = o[k], key = escape(k) + eq;
    return Array.isArray(v) ? v.map(x => key + one(x)).join(sep) : key + one(v);
  }).filter(Boolean).join(sep);
}
module.exports = { parse, stringify, escape, unescape, decode: parse, encode: stringify };
