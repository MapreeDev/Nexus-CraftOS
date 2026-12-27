// gera programas aleatorios (semente fixa) para o teste diferencial do otimizador e a saida esperada no Node:
//   node test/js/fuzz.js      grava test/js/opt/fuzzN.js e fuzzN.out
const fs = require("fs"), path = require("path"), vm = require("vm");
const DIR = path.join(__dirname, "opt");
let seed;
const rnd = n => { seed = (seed * 48271) % 2147483647; return seed % n; };
const pick = a => a[rnd(a.length)];

const CONSTS = ["0", "-0", "1", "2", "3", "-7", "10", "2.5", "NaN", "Infinity", "-Infinity", "2147483647", "-2147483648",
  "4294967295", "9007199254740991", "''", "'0'", "'3'", "' 12 '", "'0x1f'", "'abc'", "'Z'", "true", "false", "null", "undefined"];
const BIN = ["+", "-", "*", "/", "%", "&", "|", "^", "<<", ">>", ">>>", "<", ">", "<=", ">=", "==", "!=", "===", "!==", "&&", "||", "??"];
const UN = ["-", "+", "~", "!", "typeof "];

// expressao sobre os nomes em "names"; efeitos colaterais vao para o registro "log"
function expr(names, depth) {
  if (depth > 2 || rnd(10) < 3) return rnd(3) ? pick(names) : pick(CONSTS);
  const e = () => expr(names, depth + 1);
  switch (rnd(16)) {
    case 0: return `(${pick(UN)}(${e()}))`;
    case 1: return `(${e()} ? ${e()} : ${e()})`;
    case 2: return `vo(${pick(["'a'", "'b'"])}, ${e()})`;
    case 3: return `side(${e()})`;
    case 4: return `obj.${pick(["n", "s", "f", "u", "z", "nope"])}`;
    case 5: return `obj.${pick(["g0", "g1", "g2"])}`;
    case 6: return `arr[${pick(["0", "1", "2", "3", "9", "'1'", "'length'"])}]`;
    case 7: return `Math.${pick(["floor", "abs", "ceil", "sqrt"])}(${e()})`;
    case 8: return `(${e()}, ${e()})`;
    case 9: return `'s'.charCodeAt(${e()})`;
    case 10: return `o.${pick(["n", "s", "f", "g0", "g1", "g2"])}`;
    case 11: return `h(${e()}, ${e()})`;
    default: return `(${e()} ${pick(BIN)} ${e()})`;
  }
}

function statement(names, mut, depth) {
  const x = pick(mut), v = () => expr(names, 0);
  switch (rnd(depth > 1 ? 6 : 10)) {
    case 0: return `${x} = ${v()};`;
    case 1: return `${x} ${pick(["+=", "-=", "*=", "/=", "%=", "&=", "|=", "^=", "<<=", ">>=", ">>>=", "&&=", "||=", "??="])} ${v()};`;
    case 2: return rnd(2) ? `${x}${pick(["++", "--"])};` : `out(${pick(["++", "--"])}${x});`;
    case 3: return `out(${v()});`;
    case 4: return `obj.n = ${v()}; arr[${rnd(4)}] = ${v()};`;
    case 5: return `out(${x} ${pick(["<", ">", "<=", ">=", "==", "-", "+", "*"])} ${pick(CONSTS)}, ${pick(CONSTS)} ${pick(["<", ">", "-", "+"])} ${x});`;
    case 6: return `if (${v()}) { ${statement(names, mut, depth + 1)} } else { ${statement(names, mut, depth + 1)} }`;
    case 7: { const i = "i" + depth; const n = names.concat(i);
      return `for (${pick(["let", "var"])} ${i} = 0; ${i} < ${1 + rnd(4)}; ${i}++) { ${statement(n, mut, depth + 1)} ${statement(n, mut, depth + 1)} }`; }
    case 8: return `try { ${statement(names, mut, depth + 1)} ${x} = ${pick(["undefined", "null"])}; out(${x}.prop); } catch (e) { out(e.name); }`;
    default: { const k = "k" + depth; return `{ const ${k} = ${v()}; out(${k} + ${k}, ${k} - 1, ${k} < ${k}); }`; }
  }
}

function program() {
  const vars = ["a", "b", "c", "d"];
  const decl = vars.map(n => `${pick(["var", "let"])} ${n} = ${pick(CONSTS)};`).join(" ");
  const body = [];
  for (let i = 0; i < 14; i++) body.push("  " + statement(vars, vars, 0));
  // parte das funcoes captura variaveis num fecho, para cobrir os dois jeitos de guardar
  const capture = rnd(2) ? "  const peek = () => [a, b];\n  out(peek()[0]);\n" : "";
  // parametros nao tem tipo conhecido; "o" e um local que aponta para um objeto com getters
  const helper = `  const o = obj;\n  function h(p, q) { return ${expr(["p", "q", "a", "b"], 0).replace(/h\(/g, "side(")}; }\n  function w(p) { var n = 0; for (var j = 0; j < 3; j++) { n += p; p ${pick(["-=", "*=", "+="])} ${pick(CONSTS)}; } return n + j; }\n  out(w(${pick(CONSTS)}), w(c), h(a, d), o.g1, o.g0);\n`;
  return `function run() {\n  ${decl}\n${helper}${capture}${body.join("\n")}\n  out(a, b, c, d, obj.n, arr[0], arr[3], trace.join());\n}\n`;
}

const HEAD = `var line = [], trace = [];
function show(v) { if (v === 0) return 1 / v < 0 ? "-0" : "0"; if (typeof v === "string") return "'" + v + "'"; if (v === null) return "null"; if (typeof v === "object" || typeof v === "function") return "obj"; return String(v); }
function out() { line = []; for (var i = 0; i < arguments.length; i++) line.push(show(arguments[i])); console.log(line.join(" ")); }
function side(v) { trace.push("s"); return v; }
function vo(tag, v) { return { valueOf() { trace.push("v" + tag); return v; }, toString() { trace.push("t" + tag); return "" + v; } }; }
var obj = { n: 1, s: "4", f: false, u: undefined, z: 0,
  get g0() { trace.push("g0"); return false; }, get g1() { trace.push("g1"); return undefined; }, get g2() { trace.push("g2"); return 5; } };
var arr = [1, false, "7", undefined];
`;

for (let file = 1; file <= 6; file++) {
  seed = 1000 + file * 7919;
  let src = "// gerado por test/js/fuzz.js\n" + HEAD;
  const calls = [];
  for (let i = 0; i < 12; i++) {
    src += program().replace("function run()", `function run${i}()`);
    calls.push(`out("run${i}"); try { run${i}(); } catch (e) { out(e.name); }`);
  }
  src += calls.join("\n") + "\n";
  const lines = [];
  vm.runInNewContext(src, { console: { log: s => lines.push(s) } });
  fs.writeFileSync(path.join(DIR, `fuzz${file}.js`), src);
  fs.writeFileSync(path.join(DIR, `fuzz${file}.out`), lines.join("\n") + "\n");
}
