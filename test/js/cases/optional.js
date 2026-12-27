const o = {a: {b: {c: 1}}, f: null, arr: [1], fn() { return this.a.b.c; }};
console.log(o?.a?.b?.c, o.x?.b.c, o.f?.(), o.fn?.(), o.arr?.[0], o.x?.[0], o.f?.x ?? "dflt", o.a?.["b"].c);
let n = null; console.log(n?.a, n?.a.b.c, n?.(), delete n?.a);
let count = 0; n?.[count++]; console.log(count);
console.log(o.zz?.call(null), o.fn?.call(o));
