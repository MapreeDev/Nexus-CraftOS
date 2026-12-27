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
