'use strict';
const toString = Object.prototype.toString;
const ident = /^[A-Za-z_$][A-Za-z0-9_$]*$/;
const custom = Symbol.for('nodejs.util.inspect.custom');

function quote(s) {
  const q = !s.includes("'") ? "'" : !s.includes('"') ? '"' : '`';
  return q + s.replace(/\\/g, '\\\\').replace(/\n/g, '\\n').replace(/\r/g, '\\r').replace(/\t/g, '\\t')
    .split(q).join('\\' + q) + q;
}
function fnName(f) {
  const s = f.name;
  if (native.isClass(f)) return '[class ' + (s || '(anonymous)') + ']';
  return '[Function' + (s ? ': ' + s : ' (anonymous)') + ']';
}
function errorText(e) {
  const at = String(e.stack || '').split('\n').filter(l => /^\s+at /.test(l));
  const head = e.name + (e.message ? ': ' + e.message : '');
  return at.length ? head + '\n' + at.join('\n') : '[' + head + ']';
}
function ctorName(o) {
  if (Object.getPrototypeOf(o) === null) return null;
  const c = o.constructor;
  return c && c.name || 'Object';
}
function join(open, items, close, level) {
  if (!items.length) return open + close;
  const one = open + ' ' + items.join(', ') + ' ' + close;
  if (one.length + level * 2 <= 72 && !one.includes('\n')) return one;
  const pad = '  '.repeat(level);
  return open + '\n' + pad + '  ' + items.join(',\n' + pad + '  ') + '\n' + pad + close;
}
function value(v, opts, level, seen) {
  if (typeof v === 'string') return quote(v);
  if (typeof v === 'number') return v === 0 && 1 / v < 0 ? '-0' : String(v);
  if (typeof v === 'bigint') return v + 'n';
  if (typeof v === 'function') return Object.keys(v).length ? object(v, opts, level, seen) : fnName(v);
  if (v === null || typeof v !== 'object') return String(v);
  return object(v, opts, level, seen);
}
function object(o, opts, level, seen) {
  if (seen.indexOf(o) >= 0) return '[Circular *1]';
  if (typeof o[custom] === 'function') {
    const r = o[custom](opts.depth - level, opts, inspect);
    return typeof r === 'string' ? r : value(r, opts, level, seen);
  }
  if (o instanceof RegExp) return String(o);
  if (o instanceof Date) return isNaN(o.getTime()) ? 'Invalid Date' : o.toISOString();
  const name = ctorName(o);
  const isArr = Array.isArray(o);
  if (level > opts.depth) return isArr ? '[Array]' : '[' + (name || 'Object') + ']';
  seen.push(o);
  const items = [];
  const add = v => items.push(value(v, opts, level + 1, seen));
  let open = '{', close = '}', keys = Object.keys(o), prefix = '';
  if (isArr) {
    open = '['; close = ']';
    let holes = 0;
    const flush = () => { if (holes) items.push('<' + holes + ' empty item' + (holes > 1 ? 's' : '') + '>'); holes = 0; };
    for (let i = 0; i < o.length && items.length < 100; i++) {
      if (i in o) { flush(); add(o[i]); } else holes++;
    }
    flush();
    if (o.length > 100) items.push('... ' + (o.length - 100) + ' more items');
    keys = keys.filter(k => String(k >>> 0) !== k);
    if (name !== 'Array') prefix = name + '(' + o.length + ') ';
  } else if (ArrayBuffer.isView(o) && o.length !== undefined) {
    open = '['; close = ']';
    for (let i = 0; i < o.length && i < 50; i++) add(o[i]);
    if (o.length > 50) items.push('... ' + (o.length - 50) + ' more items');
    keys = [];
    prefix = name + '(' + o.length + ') ';
  } else if (o instanceof Map) {
    for (const [k, v] of o) items.push(value(k, opts, level + 1, seen) + ' => ' + value(v, opts, level + 1, seen));
    prefix = name + '(' + o.size + ') ';
  } else if (o instanceof Set) {
    for (const v of o) add(v);
    prefix = name + '(' + o.size + ') ';
  } else if (o instanceof Promise) {
    items.push('<pending>');
    prefix = 'Promise ';
  } else if (o instanceof Error) {
    keys = keys.filter(k => k !== 'stack' && k !== 'message');
    const text = errorText(o);
    if (!keys.length) { seen.pop(); return text; }
    prefix = text + ' ';
  } else if (typeof o === 'function') {
    prefix = fnName(o) + ' ';
  } else if (name === null) prefix = '[Object: null prototype] ';
  else if (name !== 'Object') prefix = name + ' ';
  for (const k of keys) {
    const d = Object.getOwnPropertyDescriptor(o, k);
    const label = ident.test(k) ? k : quote(k);
    if (d && (d.get || d.set)) items.push(label + ': [' + (d.get && d.set ? 'Getter/Setter' : d.get ? 'Getter' : 'Setter') + ']');
    else items.push(label + ': ' + value(o[k], opts, level + 1, seen));
  }
  for (const s of Object.getOwnPropertySymbols(o)) items.push('[' + String(s) + ']: ' + value(o[s], opts, level + 1, seen));
  seen.pop();
  return prefix + join(open, items, close, level);
}
function inspect(v, o) {
  return value(v, Object.assign({ depth: 2 }, o), 0, []);
}
inspect.custom = custom;

function format(f, ...args) {
  if (arguments.length === 0) return '';
  let out, i = 0;
  if (typeof f === 'string') {
    out = f.replace(/%([sdifjoOc%])/g, (m, c) => {
      if (c === '%') return '%';
      if (i >= args.length) return m;
      const a = args[i++];
      if (c === 's') {
        if (typeof a === 'string') return a;
        if (a instanceof Error) return errorText(a);
        return value(a, { depth: 0 }, 0, []);
      }
      if (c === 'd' || c === 'i') {
        if (typeof a === 'object') return 'NaN';
        return String(c === 'i' ? parseInt(a, 10) : Number(a));
      }
      if (c === 'f') return String(typeof a === 'object' ? NaN : parseFloat(a));
      if (c === 'j') return JSON.stringify(a);
      if (c === 'c') return '';
      return inspect(a, { depth: 4 });
    });
  } else args.unshift(f);
  for (; i < args.length; i++) {
    const a = args[i];
    const s = typeof a === 'string' ? a : inspect(a);
    out = out === undefined ? s : out + ' ' + s;
  }
  return out;
}

const promisifyCustom = Symbol.for('nodejs.util.promisify.custom');
function promisify(f) {
  if (typeof f !== 'function') throw new TypeError('The "original" argument must be of type function');
  if (f[promisifyCustom]) return f[promisifyCustom];
  return function (...args) {
    return new Promise((resolve, reject) => {
      f.call(this, ...args, (err, v) => err ? reject(err) : resolve(v));
    });
  };
}
promisify.custom = promisifyCustom;

function inherits(ctor, parent) {
  Object.defineProperty(ctor, 'super_', { value: parent, writable: true, configurable: true });
  Object.setPrototypeOf(ctor.prototype, parent.prototype);
}

function equal(a, b, strict, seen) {
  if (strict ? Object.is(a, b) : a == b) return true;
  if (typeof a !== 'object' || typeof b !== 'object' || a === null || b === null) return !strict && a !== a && b !== b;
  if (strict && Object.getPrototypeOf(a) !== Object.getPrototypeOf(b)) return false;
  if (Array.isArray(a) !== Array.isArray(b)) return false;
  if (a instanceof Date) return b instanceof Date && a.getTime() === b.getTime();
  if (a instanceof RegExp) return String(a) === String(b);
  if (a instanceof Error && (a.name !== b.name || a.message !== b.message)) return false;
  seen = seen || [];
  if (seen.indexOf(a) >= 0) return true;
  if (a instanceof Map || a instanceof Set) {
    if (b.size !== a.size) return false;
    const left = Array.from(b);
    for (const x of a) {
      const i = left.findIndex(y => equal(x, y, strict, seen));
      if (i < 0) return false;
      left.splice(i, 1);
    }
  }
  seen.push(a);
  const ka = Object.keys(a), kb = Object.keys(b);
  const ok = ka.length === kb.length && ka.every(k => Object.prototype.hasOwnProperty.call(b, k) && equal(a[k], b[k], strict, seen));
  seen.pop();
  return ok;
}

module.exports = {
  format, inspect, promisify, inherits,
  isDeepStrictEqual: (a, b) => equal(a, b, true),
  isArray: Array.isArray,
  types: {
    isPromise: v => v instanceof Promise, isDate: v => v instanceof Date, isRegExp: v => v instanceof RegExp,
    isMap: v => v instanceof Map, isSet: v => v instanceof Set, isUint8Array: v => v instanceof Uint8Array,
  },
  _equal: equal,
};
