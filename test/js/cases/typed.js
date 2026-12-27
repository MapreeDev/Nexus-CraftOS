const b = new ArrayBuffer(16); const u8 = new Uint8Array(b), i32 = new Int32Array(b, 0, 2), f32 = new Float32Array(b, 8);
i32[0] = -2; console.log(u8[0], u8[3], u8.length, b.byteLength, i32.length, f32.length);
f32[0] = 1.5; console.log(u8.slice(8, 12).join(), f32[0]);
const a = new Uint8Array([300, -1, 3.7]); console.log(a.join(), new Int8Array([200])[0], new Uint16Array([70000])[0], new Uint32Array([-1])[0], new Uint8ClampedArray([300, -5])[0]);
const f = new Float64Array([1.25, -0.1]); console.log(f[1], f.length, new DataView(f.buffer).getFloat64(0, true));
console.log(a.subarray(1).length, Array.from(a).join(), [...a].length, a.map(x => x + 1).join(), a.reduce((s, x) => s + x, 0), ArrayBuffer.isView(a), a instanceof Uint8Array);
const dv = new DataView(new ArrayBuffer(4)); dv.setUint16(0, 258); console.log(dv.getUint8(0), dv.getUint8(1), dv.getUint16(0, true));
console.log(new Uint8Array(3).fill(7).join(), new TextEncoder().encode("hi").join(), new TextDecoder().decode(new Uint8Array([104, 105])));
// in-range and out-of-range byte stores of every one-byte type
for (const T of [Uint8Array, Int8Array, Uint8ClampedArray]) {
  const u = new T(9)
  ;[0, 127, 200, 255, 256, -1, 1.5, '7', NaN].forEach((v, i) => { u[i] = v })
  u[20] = 1
  console.log(u.join())
}
// set between views: same type (also overlapping), another type, out of range
const w = new Uint8Array([1, 2, 3, 4, 5, 6])
w.set(w.subarray(0, 4), 2); console.log(w.join())
w.set(w.subarray(2), 0); console.log(w.join())
const d = new Float64Array(3); d.set(new Float64Array([0.5, -2]), 1); console.log(d.join())
const n = new Uint8Array(3); n.set(new Int8Array([-1, 2])); console.log(n.join())
const h = new Int16Array(4); h.subarray(1).set(new Int16Array([-300, 7])); console.log(h.join(), h[1], h.subarray(1)[0])
try { n.set(w) } catch (e) { console.log(e.name) }
const long = new Uint8Array(5000).map((_, i) => i % 251)
console.log(new TextDecoder().decode(new TextEncoder().encode("ab".repeat(3000))).length, long[4999], new TextDecoder().decode(long.subarray(65, 70)))
console.log(w[10], w[-1], w[1.5], new Int8Array([200])[0], new Uint8ClampedArray([7])[0])
