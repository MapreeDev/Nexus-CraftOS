'use strict';
const sizes = { 8: 1, 16: 2, 32: 4 };
const signed = (v, bits) => v >= 2 ** (bits - 1) ? v - 2 ** bits : v;

class Buffer extends Uint8Array {
  static from(v, a, b) {
    if (typeof v === 'string') return view(native.encode(v, a));
    if (v instanceof ArrayBuffer) return new Buffer(v, a || 0, b === undefined ? v.byteLength - (a || 0) : b);
    if (v && v.type === 'Buffer') v = v.data;
    const out = new Buffer(v.length);
    out.set(v);
    return out;
  }
  static alloc(n, fill, enc) {
    const out = new Buffer(n);
    if (fill !== undefined) out.fill(typeof fill === 'string' ? Buffer.from(fill, enc) : fill);
    return out;
  }
  static allocUnsafe(n) { return new Buffer(n); }
  static isBuffer(v) { return v instanceof Buffer; }
  static byteLength(v, enc) { return typeof v === 'string' ? native.encode(v, enc).length : v.byteLength; }
  static concat(list, total) {
    if (total === undefined) total = list.reduce((n, b) => n + b.length, 0);
    const out = new Buffer(total);
    let at = 0;
    for (const b of list) {
      const part = at + b.length > total ? b.subarray(0, total - at) : b;
      out.set(part, at);
      at += part.length;
    }
    return out;
  }
  toString(enc, start, end) {
    const part = start === undefined && end === undefined ? this : this.subarray(start || 0, end);
    return native.decode(part, enc);
  }
  subarray(start, end) {
    const n = this.length;
    const clamp = (v, d) => v === undefined ? d : v < 0 ? Math.max(n + v, 0) : Math.min(v, n);
    const a = clamp(start, 0), b = Math.max(clamp(end, n), a);
    return new Buffer(this.buffer, this.byteOffset + a, b - a);
  }
  slice(start, end) { return this.subarray(start, end); }
  fill(v, start = 0, end = this.length) {
    const src = typeof v === 'number' ? [v] : typeof v === 'string' ? Buffer.from(v) : v;
    for (let i = start; i < end; i++) this[i] = src[(i - start) % src.length];
    return this;
  }
  write(s, offset, length, enc) {
    if (typeof offset === 'string') { enc = offset; offset = 0; }
    else if (typeof length === 'string') { enc = length; length = undefined; }
    offset = offset || 0;
    const src = native.encode(s, enc);
    const n = Math.min(src.length, this.length - offset, length === undefined ? Infinity : length);
    for (let i = 0; i < n; i++) this[offset + i] = src[i];
    return n;
  }
  copy(target, at = 0, start = 0, end = this.length) {
    const n = Math.max(0, Math.min(end - start, target.length - at, this.length - start));
    target.set(this.subarray(start, start + n), at);
    return n;
  }
  equals(o) { return this.length === o.length && this.every((b, i) => b === o[i]); }
  indexOf(v, from = 0, enc) {
    if (typeof v === 'number') return super.indexOf(v, from);
    const needle = typeof v === 'string' ? Buffer.from(v, enc) : v;
    if (from < 0) from = Math.max(this.length + from, 0);
    for (let i = from; i + needle.length <= this.length; i++) {
      let j = 0;
      while (j < needle.length && this[i + j] === needle[j]) j++;
      if (j === needle.length) return i;
    }
    return -1;
  }
  includes(v, from, enc) { return this.indexOf(v, from, enc) >= 0; }
  toJSON() { return { type: 'Buffer', data: Array.from(this) }; }
  [Symbol.for('nodejs.util.inspect.custom')]() {
    let s = '';
    for (let i = 0; i < this.length && i < 50; i++) s += ' ' + (this[i] < 16 ? '0' : '') + this[i].toString(16);
    return '<Buffer' + s + (this.length > 50 ? ' ... ' + (this.length - 50) + ' more bytes' : '') + '>';
  }
}
function view(u) { return new Buffer(u.buffer, u.byteOffset, u.length); }

for (const bits of [8, 16, 32]) {
  const size = sizes[bits];
  for (const end of bits === 8 ? [''] : ['BE', 'LE']) {
    const shift = i => (end === 'LE' ? i : size - 1 - i) * 8;
    const read = function (at = 0) {
      if (at < 0 || at + size > this.length) throw new RangeError('The value of "offset" is out of range');
      let v = 0;
      for (let i = 0; i < size; i++) v += this[at + i] * 2 ** shift(i);
      return v;
    };
    const write = function (v, at = 0) {
      if (at < 0 || at + size > this.length) throw new RangeError('The value of "offset" is out of range');
      if (v < 0) v += 2 ** bits;
      for (let i = 0; i < size; i++) this[at + i] = Math.floor(v / 2 ** shift(i)) % 256;
      return at + size;
    };
    Buffer.prototype['readUInt' + bits + end] = read;
    Buffer.prototype['readInt' + bits + end] = function (at) { return signed(read.call(this, at), bits); };
    Buffer.prototype['writeUInt' + bits + end] = write;
    Buffer.prototype['writeInt' + bits + end] = write;
  }
}
module.exports = { Buffer };
