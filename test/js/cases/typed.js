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
