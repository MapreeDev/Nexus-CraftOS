# Motor JavaScript: o que se aproveita do V8, QuickJS e Hermes

O motor compila JS para Lua e roda no Cobalt (Java, sem JIT). O que V8 faz em tempo de execução
(feedback de tipos, caches em linha, recompilação) não tem onde morar aqui: o Lua gerado é fixo.

## Como medir

    luajit -joff test/js/bench/run.lua

No Cobalt (`cc.tweaked:cobalt:0.9.10`, maven.squiddev.cc) o mesmo arquivo roda com um `main` Java
de 40 linhas que dá `loadfile`, `io.open`, `os.clock` e `bit32`. Quando os dois discordam, vale o Cobalt:
ele é cerca de 7x mais lento que `luajit -joff` e não guarda `-0`.

| medida (Cobalt, Java 21) | antes | depois |
|---|---|---|
| banco de execução (9 programas) | 11,2 s | 8,8 s (1,3x) |
| ler + analisar + gerar + carregar, 973 KB de sites reais | 0,87 s | 0,66 s (1,3x) |
| o mesmo em `luajit -joff` | 0,215 s | 0,150 s (1,4x) |
| Lua gerado desses sites | 1,72 MB | 0,68 MB |

A meta de 1,5x não foi alcançada no Cobalt. O que sobra na execução é o próprio modelo (chamada como
`f[true](this, …)`, propriedade por função, `==` e coerções); na compilação, o léxico é metade do tempo
(0,35 s, ~0,9 µs por token) e trocar só a pontuação ou a captura de nomes não saiu do ruído.

## Técnicas

Caminhos relativos a `v8/src`, ao `quickjs.c` de bellard/quickjs e a `hermes/lib/Optimizer`.

| técnica | onde está no código real | faz sentido aqui? | ganho medido ou motivo da recusa |
|---|---|---|---|
| Adiar função que talvez nunca rode | V8 `parsing/preparser.h` (`PreParser`, `PreParseFunction`) | sim | limite de 60 para 20 tokens: gerar 0,37 → 0,18 s. Chamando todas uma vez, 0,153 → 0,160 s |
| Saber quais nomes são mesmo de fora | V8 `parsing/preparser.h` (escopo na pré-análise) | em parte | só parâmetros simples são descontados: variável de fora deixa de virar campo de tabela. Análise de escopo completa não foi feita |
| Caminho rápido por tipo no operador | QuickJS `OP_add`, `OP_lt` (`JS_VALUE_IS_BOTH_INT`); V8 `interpreter` | sim | `-` 0,21 → 0,13 µs; comparação deixa de fazer 6 chamadas; banco 10,8 → 8,4 s junto com o índice de array |
| Array denso com acesso direto | QuickJS `fast_array` | sim | `rawget` no índice numérico antes de qualquer `getmetatable` (incluído na linha acima) |
| Tipo local inferido | Hermes `Scalar/TypeInference.cpp`; V8 `compiler/typed-optimization.cc` | sim, já existia | só `let`/`const` por nome. `var` e parâmetro pediriam análise de fluxo: não feita |
| Dica de tipo no teste de condição | V8 `interpreter/bytecode-generator.cc` (`TypeHint`) | já existia | `truth()` usa o tipo conhecido |
| Embutido em linha, com guarda | V8 `maglev/maglev-graph-builder.h` (`ArrayPrototypePush`, reduções de `Math`) | sim, pouco | `Math.floor/ceil/abs/sqrt` agora conferem se `Math` é o de fábrica (antes ignoravam a troca); `charCodeAt` sem embrulho |
| Cache em linha e classes ocultas | V8 `ic/accessor-assembler.cc` (`LoadIC`), `objects/map.h` | não | o "shape" já existe para a ordem das chaves; a leitura em tabela Lua já é um hash nativo. Um cache por ponto custaria mais que o acesso |
| Dobrar constantes | V8 `compiler/constant-folding-reducer.cc`; Hermes `InstSimplify.cpp` | não | 973 KB de sites reais têm 20 operações entre literais em 240 mil nós (o minificador já dobrou). Só `+ - * /` de números e textos, que já existia |
| Remover código morto | V8 `compiler/dead-code-elimination.cc`; Hermes `DCE` | não | nos mesmos sites: 0 `if` de literal, 3 comandos depois de `return` |
| Inline de função do programa | Hermes `Scalar/Inlining.cpp` (`canBeInlined`) | não | exige provar quem é chamado; aqui cada módulo é compilado só e o valor pode ser trocado. Mudaria pilha e `this` |
| Pular verificação de TDZ | V8 `bytecode-generator.cc` (`HoleCheckElisionScope`) | não se aplica | o motor não emite verificação de TDZ |
| Passe sobre a árvore (`opt.lua`) | Hermes `PassManager/Pipeline.cpp` | não por ora | nenhuma técnica aceita precisou de um passe novo |

## Correção

`test/js/fuzz.js` gera programas com semente fixa e grava a saída do Node em `test/js/opt/`;
`test/js/opt.lua` roda os mesmos programas no motor (sem Node no CI). Ele achou e ficou coberto: getter que
devolve falso lido duas vezes, inteiro acima de 2^53 impresso com todos os dígitos.

Limites conhecidos, anteriores a este trabalho:
- no Cobalt `-0` vira `0` (o teste aceita);
- `Proxy` de array com índice numérico que devolve falso chama a armadilha `get` duas vezes;
- erro de sintaxe dentro de função adiada só aparece na primeira chamada (agora vale a partir de 20 tokens).

## Second round

### Large scripts: function bodies are not kept

Above 60 KB of source (`R.stripFrom`), when the lexer closes a function body longer than 40 tokens it
replaces the whole body with one `lazy` token (names used, position, line); the parser lexes that slice
again only if the function runs (V8 `PreParser`, except that not even the tokens are kept).
`test/js/strip.lua` runs the same programs with and without it.

| file (Cobalt) | compile time before/after | retained memory before/after |
|---|---|---|
| github `core` 461 KB | 1.0 / 1.0 s | 16.4 / 7.5 MB |
| github `code-view` 381 KB | 0.53 / 0.56 s | 14.3 / 2.8 MB |
| instagram 4 MB | 2.2 / 2.0 s | 123 / 22 MB |

The longest pause between two yields while compiling stayed at 0.2 s, so the 7 s limit is not what binds.
Trap: the tree is walked with `pairs`, so no table field of a node may point at the tokens (they sit in a
closure; with a table, 1 s became 40 s).

### The 400 KB per script / 1 MB per page caps (`web.lua`)

| page | caps tried | time to ready | live memory | on screen |
|---|---|---|---|---|
| github.com (repository) | 500 K / 4 M (module graph: 37 files, 3.0 MB) | 2.2 -> 7.5 s | 30 -> 148 MB | same; `customElements.upgrade` and selector errors remain |
| neotrip.ai/pt/travelers | 700 K / 2 M | 1.6 -> 2.6 s | 36 -> 54 MB (peak +55 MB) | same |
| instagram.com | 5 M / 7 M | 1.5 -> 5.9 s | 26 -> 54 MB | still blank, no error logged |

None of the three looks better, so the caps stay. What github did show was missing
`<script type="importmap">` and `Promise.withResolvers` (both added) and `customElements.upgrade` (DOM).

### Evaluated and not done

- **Tree pass** (dead code, constants, inlining, polyfills): 7.4 MB of the three sites contain no
  `if(!1)`, one `process.env.NODE_ENV` and 11 `typeof process`. The minifier already did it. A module
  nobody requires was already not compiled, and now its tokens are not kept either.
- **On-disk cache of the compiled Lua**: nothing can guarantee the file was not replaced (every program
  on the computer may write anywhere, and there is no place for a digest out of its reach). It also does
  not fit: the travelers Lua is 672 KB against ~400 KB free. The gain would be under 1 s per page.
- **Compiling in the Java relay**: it could run this same compiler (embedded Cobalt) and send the Lua.
  Only `load` would stay on the computer, 3% of the compile time (travelers: 0.015 of 0.53 s). It needs
  compiling without deferred functions (or serialising their data), a protocol and the engine version in
  the key. Worth it only for a page that spends seconds compiling; today the time goes into running.
- **Faster lexer** (punctuation shortcut, first-character table): within noise.
- **The 1.5x speed target was not reached.** In the site profiles the engine's share is the lexer (~20%
  of samples on neotrip) and the generator walk (~8%); the rest is the DOM and CSS.

### Long native loops

A Lua native never yields. An array method over more than 2,000,000 positions throws `RangeError`;
`sort` and the RegExp engine call `R.pulse` (yields and charges the budget). `test/js/hostile.lua`.

### Compatibility

`Intl` for pt-BR and en-US lives in `intl.lua`, loaded on first use; `test/js/intl.js` and `compat.js`
are compared with Node's output. `test/js/conf`: 56 -> 64 passing of 93. test262, every sixth file of
the round's list (2378 cases): 1213 -> 1295 passing (built-ins 820 -> 890, language 393 -> 405).
Known losses: array-likes with lengths near 2^53 now hit the `RangeError` above.

## Ideas from JavaScriptCore and Bun

Neither JIT tiers nor inline caches carry over (the output is fixed Lua); what does is how work is
cached or skipped. Paths are under `WebKit/Source/JavaScriptCore`. Cobalt, Java 21, before -> after:

| taken | source | case | measured |
|---|---|---|---|
| for-in walks the object's shape, no key lists | `runtime/JSPropertyNameEnumeratorInlines.h` (enumerator cached per Structure) | `for in` + `hasOwnProperty`, 60k keys | 1534 -> 427 ms |
| regex: one start under `^`, skip positions without the mandatory first byte | `yarr/YarrPattern.cpp` (`optimizeBOL`), `yarr/YarrJIT.cpp` (`BoyerMooreInfo`) | anchored `test` x40k / scan for `key=(\w+)` | 190 -> 85 ms / 107 -> 74 ms |
| `await` of a primitive makes no wrapper promise | `runtime/JSPromise.cpp` (`resolveWithInternalMicrotaskForAsyncAwait`) | 20k awaits | 60 -> 40 ms |
| direct store of a byte in one-byte typed arrays | indexed storage by type | 60k `Uint8Array` stores | 139 -> 107 ms |
| number siblings once per parent in selector queries | (ours, found in the React profile) | `li > span` over 500 items, x3 | 339 -> 13 ms |

On whole programs:

| profile (JS time) | before | after |
|---|---|---|
| React 18, 2000 nodes: page load | 2390 / 2440 ms | 1992 / 1866 ms |
| React 18: 3 updates of every row | 600 / 610 ms | 470 / 531 ms |
| React 18: 3 selections | 467 / 489 ms | 335 / 352 ms |
| react.dev/learn | 2049 ms | 1769 ms |
| github.com (repository) | 574 ms | 523 ms |
| Node server, 200 requests | 0.32-0.34 s | 0.32-0.37 s |

**The 1.5x target was not reached**: React gains 1.2x to 1.4x and the HTTP server nothing. After these
changes no single engine function dominates either profile; what is left is the model itself (calls as
`f[true](this, ...)`, a `type` check per property read, objects with a shape beside the Lua table),
lazy compilation and the DOM. Going further needs a faster Lua VM or native helpers on the Java side.

Not taken:

- **Longer shape chains** (`Structure::s_maxTransitionLength` is 128, ours 24): a 25-property
  constructor went 100 -> 83 ms, but React fibers have 22 properties and every longer chain costs
  memory for objects used as maps.
- **Bytecode and transpiler caches** (`runtime/CachedTypes.h`, Bun `jsc/RuntimeTranspilerCache.rs`):
  same reasons as the on-disk cache above.
- **Bun's DCE, constant inlining and syntax minification** (`js_parser/parser.rs`): sites arrive
  minified, as measured above.
- **Lazy parsing** (`parser/SourceProviderCache.cpp`): already done.
- **Corked writes** (Bun `runtime/server/ServerWebSocket.rs`): the server profile shows no write cost
  worth batching.
- **LLInt, inline caches, DFG inlining, escape analysis**: they need generated machine code or a
  bytecode of our own, and an interpreter in Lua on top of Lua would be slower than the Lua we emit.
