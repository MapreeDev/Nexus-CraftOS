# Nexus JavaScript conformance

Measured at commit `b5ce7c8` (frozen copy, with `git archive HEAD`), in the simulator, with LuaJIT `-joff` and Lua 5.5. Nothing was measured inside Minecraft (Cobalt).

    luajit test/js/conf/run.lua            # minimal cases (today: 35 ok, 58 failures)
    luajit test/js/conf/run.lua <other-repo-dir>

The cases are in `cases.lua` and were written by hand, without test262 code.

## test262 (sample)

14,266 cases, up to 30 per folder, 2 s limit per case. `intl402`, `annexB`, `staging` and `Temporal` were left out.

| area | passed |
|---|---|
| total | 7088 / 14266 (50%) |
| synchronous | 6808 / 13702 (50%) |
| asynchronous | 280 / 564 (50%) |
| language | 2297 / 3537 (65%): expressions 71%, statements 62%, module-code 44%, literals 56%, eval-code 5% |
| built-ins | 4791 / 10729 (45%) |
| best built-ins | parseInt/parseFloat 90%, WeakSet 80%, String 72%, Object 72%, Function 69%, Array 67%, WeakMap 67% |
| worst built-ins | Iterator 2%, TypedArray 18%, ArrayBuffer 22%, RegExp 30%, Symbol 34%, DataView 41%, Proxy 41%, Promise 42% |
| zeroed | Atomics, SharedArrayBuffer, BigInt, DisposableStack, AsyncDisposableStack, ShadowRealm, WeakRef, FinalizationRegistry |

### Root causes (approximate number of failures)

| cause | failures |
|---|---|
| no BigInt (literal, function, `BigInt64Array`) | ~810 |
| `name`/`length`/`prototype` of functions with wrong descriptors | ~580 |
| no *early errors* (invalid code is accepted and runs) | ~420 |
| no `Iterator` and its helpers | ~360 |
| no `SharedArrayBuffer`/`Atomics` | ~250 |
| `$262` and the like from the host (they do not exist in sites) | up to ~250 |
| no `eval` | ~200 |
| no `DisposableStack` and `using` | ~200 |
| `Cannot read properties of undefined` (missing method or prototype: TypedArray, `Symbol.species`, new Set/Promise/Object methods) | ~900 |

About 40 `module-code` failures (`assert is not defined`) come from my runner, not from the engine.

## Real sites

16 pages downloaded. Four answered 403 (Stack Overflow, npm, CurseForge, Planet Minecraft) and were left out. The remaining 12 are the base of the counts.

"As is" = current caps (400 kB per script, 1 MB in total). "No cap" = caps removed only in the copy. The time is the sum of `R.run` (compiling and running the top level), with `-joff`, on a PC.

| site | scripts (kB) | as is | no cap: ran without error, time | first error |
|---|---|---|---|---|
| github | 5 (2820) | 3 run, 0 ok | 0/5, 0.55 s | `performance.mark` is undefined; then more than 60 upvalues (Cobalt too) and import `@github/wp-runtime` (importmap) |
| wikipedia | 4 (80) | 3/3 | 3/3, <0.01 s | none |
| reddit | 1 (0.4) | 1/1 | 1/1 | rejected promise: reads `'0'` of undefined |
| youtube | 39 (2111) | 0 run | 0 run | the browser switches to TV mode; the 39 compile |
| shop.test | 70 (983) | 60/70, 0.33 s | 60/70, 0.32 s | `SyntaxError 'Seus'` (curly quotes); 9 × `chunk path empty` (`document.currentScript`) |
| g1 | 40 (2816) | 30/35, 0.36 s | 35/42, 1.19 s (did not finish in 55 s) | `eval is not defined` |
| hn | 1 (5) | 1/1 | 1/1 | none |
| mdn | 6 (170) | 5/6, 0.19 s | 5/6, 0.18 s | more than 60 upvalues (Cobalt too) |
| minecraft.wiki | 7 (57) | 6/6 | 6/6 | none |
| modrinth | 2 (2681) | bundle discarded | 1/2, 0.13 s | `BigInt literals are not supported` |
| discord | 29 (8853) | 7/7 (did not finish in 55 s) | 7/7 (did not finish) | none up to where it ran |
| instagram | 7 (6412) | 7/7, 0.13 s, with scripts discarded by the cap | 9/9, 0.71 s | size cap; without the cap there is no error, but I did not check whether the page draws |

"Ran without error" only covers the top-level code; it does not mean the page works.

## Lua limits

- The 215 downloaded scripts were compiled in full (no *lazy*) with Lua 5.5: 213 compile. The 2 that do not: BigInt (modrinth) and one that starts with `<` (discord).
- `luac -l` on the 60 largest generators: up to 89 upvalues (limit 255), 206 *slots* (limit 255), 25,907 constants. No jump errors.
- **The 60-upvalue limit also applies in the game** (seen in `js.log` inside Minecraft). The generator passes the helpers to the chunk environment when it overflows (`test/js/upvalues.lua`).
- Overflows that also happen in PUC Lua: chain of 1000 `else if` (`C stack overflow`). In LuaJIT, in addition: array with 100k elements, sum of 5000 terms, recursion of 20k.
- Compiling `g1/026.js` (311 kB) in full, without *lazy*, takes 44 s; with *lazy*, 0.11 s. The cost may come back when the functions are called.

## 15 fixes, by (affected sites × ease)

Ease: 3 = hours, 2 = one day, 1 = several days. "Sites" is the number of the 12 that use the feature (static analysis; use does not mean it breaks). Lines from commit `b5ce7c8`.

| # | fix | sites | ease | case in `cases.lua` | where |
|---|---|---|---|---|---|
| 1 | `performance.mark/measure/getEntries*` | 10 | 3 | `performance.mark('a')` | `js/lib2.lua:1042` |
| 2 | URL parts on `<a>` (`pathname`, `hash`...) | ≤10 | 3 | `a.href='/x?q=1#h'; a.pathname` | `js/dom.lua:778` |
| 3 | `document.visibilityState`, `referrer`, `domain` | 8 | 3 | `document.visibilityState` | `js/dom.lua:584` |
| 4 | `open`, `getSelection`, `pageX/YOffset`, `scrollTo` | 8 | 3 | `pageYOffset===0` | `js/dom.lua` |
| 5 | do not replace curly quotes (nor remove combining accents) in **scripts and JSON** | 6 | 3 | `var s="“a”"` | `web.lua:583`, `webnet.lua:14` and `:170` |
| 6 | cap of 400 kB / 1 MB per page | 6 | 3 (measure memory in the game) | 500 kB script | `web.lua:596` |
| 7 | `DOMException`, `reportError`, `new Image()` | 7 | 3 | `new DOMException('x','AbortError')` | `js/dom.lua` |
| 8 | `attributes`, `namespaceURI`, `getRootNode`, `compareDocumentPosition` | 8 | 2 | `d.attributes.length` | `js/dom.lua` |
| 9 | `Blob`, `FormData`, `Response` | 7 | 2 | `new Response('{}').json()` | `js/dom.lua` (near `Request`, `:950`) |
| 10 | `document.createEvent` / `initEvent` | 6 | 2 | (no case) | `js/dom.lua:842` |
| 11 | global `eval` | 6 | 2 | `eval('1+2')===3` | `js/lib.lua:348` (same path as `new Function`) |
| 12 | `Iterator` and helpers | ≤6 | 2 | `[1,2].values().map(...)` | `js/lib.lua` |
| 13 | `document.currentScript` (breaks shop.test's Next/Turbopack) | 2 | 3 | `document.currentScript.tagName` | `web.lua`, `nextScript` + `js/dom.lua:584` |
| 14 | BigInt (at least accept the literal so the bundle loads) | 5 | 1 | `typeof 1n` | `js/lex.lua:136` |
| 15 | `createTreeWalker` / `NodeFilter` | 4 | 2 | `createTreeWalker(body, ...)` | `js/dom.lua` |

Outside the list, but seen: `importmap` (GitHub and Modrinth, `web.lua:459`), which is the likely cause of `Cannot find module`; function descriptors and *early errors*, which weigh a lot in test262 and little on sites.
