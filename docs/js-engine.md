# JavaScript engine

`src/nexus/js/` compiles JavaScript to Lua and runs it on Cobalt (Java, no JIT). The output is fixed Lua, so what V8 or JavaScriptCore do at run time (type feedback, inline caches, recompiling) has nowhere to live.

## How it works

1. `lex.lua` makes tokens, `parse.lua` a tree, `gen.lua` Lua source, which `load` compiles.
2. `core.lua` is the runtime; `lib.lua`, `lib2.lua` and `bigint.lua` the built-ins; `intl.lua` (pt-BR and en-US) is loaded on first use; `dom.lua` and `webapi.lua` serve pages.
3. **Deferred functions**: a function body longer than 20 tokens is compiled only when first called. A syntax error inside it shows up only then.
4. **Large scripts**: above 60 KB of source, a function body over 40 tokens is not even kept as tokens. It is read again from the source if the function runs.
5. When a chunk would exceed Cobalt's 60 upvalues, helpers come from its environment instead.

Trap: the tree is walked with `pairs`, so no table field of a node may point to the token list. Tokens stay in a closure; as a table field, a 1 s compile became 40 s.

## Limits in the browser

| limit | value |
|---|---|
| script size | 400 KB each, 1.5 MB per page |
| run time per entry | 4 s |
| time to fetch module imports | 20 s |
| array method over more than 2,000,000 positions | `RangeError` |

Lua native loops never yield; `sort` and the RegExp engine yield and count against the budget.

Known gaps: on Cobalt `-0` becomes `0`; a `Proxy` over an array whose numeric index returns false calls the `get` trap twice.

## Measuring

    luajit -joff test/js/bench/run.lua

When LuaJIT and Cobalt disagree, Cobalt decides: it is about 7 times slower than `luajit -joff`. To run on Cobalt (`cc.tweaked:cobalt` from maven.squiddev.cc), a short Java `main` has to provide `loadfile`, `io.open`, `os.clock` and `bit32`; it is not part of this repository.

Last recorded on Cobalt, Java 21:

| measure | value |
|---|---|
| benchmark set (9 programs) | 8.8 s |
| read, parse, generate and load 973 KB of real site scripts | 0.66 s |
| Lua generated from them | 0.68 MB |
| React 18, 2000 nodes: page load | 1.9 to 2.0 s |
| React 18: 3 updates of every row | 0.47 to 0.53 s |
| react.dev/learn, script time | 1.8 s |

Retained memory with and without dropping function bodies: 7.5 vs 16.4 MB (461 KB script), 22 vs 123 MB (4 MB of scripts).

## Correctness tests

`test/js/fuzz.js` writes programs from a fixed seed with Node's output into `test/js/opt/`; `test/js/opt.lua` runs them without Node. `test/js/strip.lua` compares both ways of keeping functions. `test/js/hostile.lua` covers runaway scripts. `test/js/conf/run.lua` runs hand-written conformance cases.

## What paid off

| technique | idea from | effect |
|---|---|---|
| defer functions that may never run | V8 preparser | generation halved |
| fast path by type on operators, direct access to dense arrays | QuickJS | benchmark set 10.8 to 8.4 s |
| inline `Math` calls and `charCodeAt`, with a guard | V8 Maglev | small |
| `for in` walks the object's shape | JavaScriptCore | 1534 to 427 ms (60k keys) |
| RegExp: skip start positions ruled out by `^` or a mandatory byte | JavaScriptCore Yarr | up to 2x |
| no wrapper promise when awaiting a primitive | JavaScriptCore | 60 to 40 ms (20k awaits) |
| number siblings once per parent in selector queries | our own profile | 339 to 13 ms |
| lexer: no call per name or punctuator, one lookup for a lone punctuator | Bun lexer | 420 to 320 ms (1.26 MB) |
| infer numeric variables only where a `let` or `const` is declared | our own profile | compile 860 to 740 ms |
| typed arrays: unsigned bytes read directly, bytes moved in blocks | JavaScriptCore typed arrays | 228 to 38 ms; HTTP server 560 to 340 ms (60 requests) |
| `push` and `pop` on a plain array without helper calls | JavaScriptCore array modes | 1.25 to 1.08 s (stack benchmark) |
| one walk per MutationObserver delivery, unchanged snapshots kept | our own profile | 440 to 200 ms (40 deliveries, 1500 nodes) |

## Rejected, and why

| idea | reason |
|---|---|
| inline caches and hidden classes per access | a Lua table read is already a native hash; a cache would cost more |
| constant folding, dead code removal, inlining | real sites arrive minified: almost nothing left to remove |
| a separate pass over the tree | no accepted technique needed it |
| longer shape chains | faster constructors, but more memory for objects used as maps |
| caching the compiled Lua on disk | any program can replace the file, with no safe place for a digest; and it does not fit on the disk |
| compiling in the relay | `load` is only about 3% of compile time, and it would need a protocol |
| testing punctuation before names and spaces in the lexer | 4%, within noise |
| raising the script limits | tried on three large sites: more time and memory, nothing better on screen |
| JIT tiers, own bytecode | an interpreter in Lua on top of Lua is slower than the Lua we emit |

The goal of 1.5x overall speed was not reached. What remains is the model itself (calls as `f[true](this, ...)`, a type check on each property read) and the DOM. Going further needs a faster Lua VM or helpers in Java.
