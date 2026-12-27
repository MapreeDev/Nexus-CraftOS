# Conformidade do JavaScript do Nexus

Medido no commit `b5ce7c8` (cópia congelada, com `git archive HEAD`), no simulador, com LuaJIT `-joff` e Lua 5.5. Nada foi medido dentro do Minecraft (Cobalt).

    luajit test/js/conf/run.lua            # casos mínimos (hoje: 35 ok, 58 falhas)
    luajit test/js/conf/run.lua <outro-dir-do-repo>

Os casos estão em `cases.lua` e foram escritos à mão, sem código do test262.

## test262 (amostra)

14.266 casos, até 30 por pasta, limite de 2 s por caso. Ficaram de fora `intl402`, `annexB`, `staging` e `Temporal`.

| área | passou |
|---|---|
| total | 7088 / 14266 (50%) |
| síncronos | 6808 / 13702 (50%) |
| assíncronos | 280 / 564 (50%) |
| language | 2297 / 3537 (65%): expressions 71%, statements 62%, module-code 44%, literals 56%, eval-code 5% |
| built-ins | 4791 / 10729 (45%) |
| built-ins melhores | parseInt/parseFloat 90%, WeakSet 80%, String 72%, Object 72%, Function 69%, Array 67%, WeakMap 67% |
| built-ins piores | Iterator 2%, TypedArray 18%, ArrayBuffer 22%, RegExp 30%, Symbol 34%, DataView 41%, Proxy 41%, Promise 42% |
| zerados | Atomics, SharedArrayBuffer, BigInt, DisposableStack, AsyncDisposableStack, ShadowRealm, WeakRef, FinalizationRegistry |

### Causas raiz (número aproximado de falhas)

| causa | falhas |
|---|---|
| sem BigInt (literal, função, `BigInt64Array`) | ~810 |
| `name`/`length`/`prototype` de funções com descritores errados | ~580 |
| sem *early errors* (código inválido é aceito e executa) | ~420 |
| sem `Iterator` e seus helpers | ~360 |
| sem `SharedArrayBuffer`/`Atomics` | ~250 |
| `$262` e afins do hospedeiro (não existem em sites) | até ~250 |
| sem `eval` | ~200 |
| sem `DisposableStack` e `using` | ~200 |
| `Cannot read properties of undefined` (método ou protótipo ausente: TypedArray, `Symbol.species`, métodos novos de Set/Promise/Object) | ~900 |

Cerca de 40 falhas de `module-code` (`assert is not defined`) são do meu runner, não do motor.

## Sites reais

16 páginas baixadas. Quatro responderam 403 (Stack Overflow, npm, CurseForge, Planet Minecraft) e ficaram de fora. Os 12 restantes são a base das contagens.

"Como está" = tetos atuais (400 kB por script, 1 MB no total). "Sem teto" = tetos retirados só na cópia. O tempo é a soma do `R.run` (compilar e executar o topo), com `-joff`, num PC.

| site | scripts (kB) | como está | sem teto: rodaram sem erro, tempo | primeiro erro |
|---|---|---|---|---|
| github | 5 (2820) | 3 rodam, 0 ok | 0/5, 0,55 s | `performance.mark` é undefined; depois mais de 60 upvalues (o Cobalt também) e import `@github/wp-runtime` (importmap) |
| wikipedia | 4 (80) | 3/3 | 3/3, <0,01 s | nenhum |
| reddit | 1 (0,4) | 1/1 | 1/1 | promessa rejeitada: lê `'0'` de undefined |
| youtube | 39 (2111) | 0 rodam | 0 rodam | o navegador desvia para o modo TV; os 39 compilam |
| neotrip | 70 (983) | 60/70, 0,33 s | 60/70, 0,32 s | `SyntaxError 'Seus'` (aspas tipográficas); 9 × `chunk path empty` (`document.currentScript`) |
| g1 | 40 (2816) | 30/35, 0,36 s | 35/42, 1,19 s (não terminou em 55 s) | `eval is not defined` |
| hn | 1 (5) | 1/1 | 1/1 | nenhum |
| mdn | 6 (170) | 5/6, 0,19 s | 5/6, 0,18 s | mais de 60 upvalues (o Cobalt também) |
| minecraft.wiki | 7 (57) | 6/6 | 6/6 | nenhum |
| modrinth | 2 (2681) | bundle descartado | 1/2, 0,13 s | `BigInt literals are not supported` |
| discord | 29 (8853) | 7/7 (não terminou em 55 s) | 7/7 (não terminou) | nenhum até onde rodou |
| instagram | 7 (6412) | 7/7, 0,13 s, com scripts descartados pelo teto | 9/9, 0,71 s | teto de tamanho; sem teto não há erro, mas não verifiquei se a página desenha |

"Rodaram sem erro" é só o código de topo, não quer dizer que a página funciona.

## Limites do Lua

- Os 215 scripts baixados foram compilados por inteiro (sem *lazy*) com Lua 5.5: 213 compilam. Os 2 que não: BigInt (modrinth) e um que começa com `<` (discord).
- `luac -l` nos 60 maiores geradores: até 89 upvalues (limite 255), 206 *slots* (limite 255), 25.907 constantes. Nenhum erro de salto.
- **O limite de 60 upvalues vale também no jogo** (visto no `js.log` dentro do Minecraft). O gerador passa os ajudantes para o ambiente do chunk quando estoura (`test/js/upvalues.lua`).
- Estouros que também ocorrem no PUC Lua: cadeia de 1000 `else if` (`C stack overflow`). No LuaJIT, além disso: array com 100 mil elementos, soma de 5000 termos, recursão de 20 mil.
- Compilar o `g1/026.js` (311 kB) inteiro, sem *lazy*, leva 44 s; com *lazy*, 0,11 s. O custo pode reaparecer quando as funções forem chamadas.

## 15 correções, por (sites afetados × facilidade)

Facilidade: 3 = horas, 2 = um dia, 1 = vários dias. "Sites" é o número dos 12 que usam o recurso (análise estática; uso não significa que quebra). Linhas do commit `b5ce7c8`.

| # | correção | sites | fac. | caso em `cases.lua` | onde |
|---|---|---|---|---|---|
| 1 | `performance.mark/measure/getEntries*` | 10 | 3 | `performance.mark('a')` | `js/lib2.lua:1042` |
| 2 | partes de URL em `<a>` (`pathname`, `hash`...) | ≤10 | 3 | `a.href='/x?q=1#h'; a.pathname` | `js/dom.lua:778` |
| 3 | `document.visibilityState`, `referrer`, `domain` | 8 | 3 | `document.visibilityState` | `js/dom.lua:584` |
| 4 | `open`, `getSelection`, `pageX/YOffset`, `scrollTo` | 8 | 3 | `pageYOffset===0` | `js/dom.lua` |
| 5 | não trocar aspas tipográficas (nem remover acentos combinantes) em **scripts e JSON** | 6 | 3 | `var s="“a”"` | `web.lua:583`, `webnet.lua:14` e `:170` |
| 6 | teto de 400 kB / 1 MB por página | 6 | 3 (medir memória no jogo) | script de 500 kB | `web.lua:596` |
| 7 | `DOMException`, `reportError`, `new Image()` | 7 | 3 | `new DOMException('x','AbortError')` | `js/dom.lua` |
| 8 | `attributes`, `namespaceURI`, `getRootNode`, `compareDocumentPosition` | 8 | 2 | `d.attributes.length` | `js/dom.lua` |
| 9 | `Blob`, `FormData`, `Response` | 7 | 2 | `new Response('{}').json()` | `js/dom.lua` (perto de `Request`, `:950`) |
| 10 | `document.createEvent` / `initEvent` | 6 | 2 | (sem caso) | `js/dom.lua:842` |
| 11 | `eval` global | 6 | 2 | `eval('1+2')===3` | `js/lib.lua:348` (mesmo caminho de `new Function`) |
| 12 | `Iterator` e helpers | ≤6 | 2 | `[1,2].values().map(...)` | `js/lib.lua` |
| 13 | `document.currentScript` (derruba o Next/Turbopack do neotrip) | 2 | 3 | `document.currentScript.tagName` | `web.lua`, `nextScript` + `js/dom.lua:584` |
| 14 | BigInt (ao menos aceitar o literal para o bundle carregar) | 5 | 1 | `typeof 1n` | `js/lex.lua:136` |
| 15 | `createTreeWalker` / `NodeFilter` | 4 | 2 | `createTreeWalker(body, ...)` | `js/dom.lua` |

Fora da lista, mas visto: `importmap` (GitHub e Modrinth, `web.lua:459`), que é a causa provável do `Cannot find module`; descritores de funções e *early errors*, que pesam muito no test262 e pouco nos sites.
