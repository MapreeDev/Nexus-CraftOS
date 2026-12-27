# Nexus-CraftOS

Navegador de internet para computadores do CC: Tweaked (CraftOS), com motor próprio de HTML e CSS em Lua. Mostra páginas com cores, colunas, títulos grandes e fotos (JPEG, PNG e SVG), no computador e nos monitores ligados a ele.

## Instalar

No computador do jogo:

```
wget run https://raw.githubusercontent.com/MapreeDev/Nexus-CraftOS/main/install.lua
```

Depois digite `nexus`, ou `nexus neotrip.ai`. Quando sai versão nova, a página inicial mostra o botão "Atualizar"; rodar o instalador de novo também atualiza. Precisa de computador avançado para ter cores.

A instalação grava o navegador (cerca de 350 KB; o disco padrão de um computador tem 1 MB). O que só alguns usam é baixado na primeira vez, com aviso na tela:

| parte | quando baixa | tamanho gravado |
|---|---|---|
| JavaScript | primeira página com scripts | cerca de 360 KB |
| Node | `node` ou `zap` | cerca de 90 KB, mais o JavaScript |
| Zap | `zap` | cerca de 30 KB |
| WebP | primeira imagem `.webp` | cerca de 35 KB |
| player de vídeo | primeiro vídeo ou endereço do YouTube | cerca de 10 KB |
| placa de vídeo (WebGPU) | página que usa `navigator.gpu` | cerca de 40 KB |
| Doom | `doom` ou o botão | cerca de 15 KB |
| explorador de arquivos | botão "Arquivos" | cerca de 8 KB |
| verificação da rede do jogo | ao aprovar um site da rede | cerca de 3 KB |

As partes vêm sempre da versão instalada: o instalador anota em `/nexus/manifest` a soma de cada arquivo publicado. Se a publicada mudou, o Nexus inteiro é atualizado junto. Sem rede ou sem espaço, nada fica pela metade e a tela diz o que faltou. A atualização mantém as partes que já estão no computador (quem tinha tudo continua com tudo) e apaga o que saiu do projeto, só entre os arquivos que o próprio Nexus instalou.

## Usar

| Ação | Como |
|---|---|
| Abrir site ou buscar | toque na barra de cima, escreva e aperte Enter (o endereço vem selecionado; setas para editar) |
| Voltar, avançar, recarregar | `<` `>` `R` |
| Rolar | roda do mouse, setas, Page Up/Down, `^` `v` |
| Buscar vídeo | `yt nome do vídeo` |
| Abrir o player | botão "Player de vídeo" ou `play endereço` / `play busca` |
| Arquivos do computador e disquetes | botão "Arquivos" (só leitura) |
| Mensagens entre jogadores | no computador que serve: `zap`; nos outros, o botão "Zap" da página inicial |
| Escrever num campo | toque nele e digite no teclado do computador; Tab e Shift+Tab trocam de campo, Ctrl+U limpa, Enter envia |
| Sair | Ctrl+T |

Com monitor avançado, o site aparece nele e no computador, cada um com o seu desenho. Monitores podem ser ligados ou retirados com o navegador aberto.

JavaScript básico: scripts simples funcionam; sites que dependem de módulos ou de frameworks grandes ainda aparecem incompletos.
Formulários são enviados por GET ou POST. Não envia arquivos.

### Login e dados dos sites

O login comum funciona: cookies, `localStorage`, redirecionamentos e a proteção CSRF dos sites. O que o site marca com validade (o "lembrar de mim") e o `localStorage` ficam no arquivo `/.nexus-dados` e valem depois de fechar; cookies de sessão somem ao sair.

**Quem usa este computador consegue ler esse arquivo** (e quem tiver acesso ao mundo do jogo também). Ele não é cifrado. Em computador compartilhado, não marque "lembrar" e apague os dados depois de usar.

O que um site `.local` guarda vale para o nome junto com o computador dono: se o nome passar para outro computador, ele começa do zero.

Para ver e apagar por site, digite `local/dados` na barra de endereço. No disco há teto: 16 KB de `localStorage` por origem e 48 KB no total.

## Vídeo com som

O CraftOS não decodifica vídeo, então o `nexus-relay.jar` converte antes. Sem ele o Nexus continua funcionando: um vídeo do YouTube mostra a capa e o título.

Baixe o jar na [página de releases](https://github.com/MapreeDev/Nexus-CraftOS/releases/latest) e use de um dos dois jeitos:

- **No servidor** (NeoForge 1.21.1 com CC: Tweaked): coloque o jar na pasta `mods` e reinicie. Nada de `set` nem de regra HTTP; quem joga não precisa do mod.
- **Fora do jogo** (Java 21): `java -Xmx320m -jar nexus-relay.jar [porta] [endereço]` (padrão: 8791 em 127.0.0.1) e, no computador, `set nexus.tv http://endereco-do-servico:8791`. O serviço não tem senha: deixe-o numa rede interna e libere só ele no `computercraft-server.toml`, antes da regra `$private`.

Para ter som, encoste um speaker no computador. O YouTube pode recusar vídeos; os filmes livres da página inicial não dependem dele. Detalhes, medições e licenças em [`relay/README.md`](relay/README.md).

Em outros sites, o player da página vira um botão "Tocar vídeo" (`<video>`, `og:video`, JSON-LD, MP4/WebM/HLS direto e player em iframe): o relay baixa e converte. No player: espaço pausa, setas voltam/avançam 10 s e mudam o volume (ou `-` `+` no alto), Backspace volta à página. Não toca vídeo com DRM, ao vivo, atrás de login ou captcha, nem player que monta o vídeo por script dentro de outra página.

Em "Arquivos" abrem páginas `.html`, texto, imagens, `.dfpwm` (no speaker), `.bimg` e `.nfp`, direto do disco. MP4 do disco não toca.

## Servidor acessível de fora

Um computador pode publicar um servidor HTTP na internet pelo `nexus-relay.jar` e pelo `cloudflared` instalado no servidor do jogo. Vem **desligado**: o dono liga com `tunnel.enabled=true` em `config/nexus-relay.properties` e desliga apagando a linha. Qualquer pessoa com o endereço acessa, sem senha. Configuração, limites e riscos em [`relay/README.md`](relay/README.md#túnel-servidor-do-jogo-aberto-para-fora).

## Doom

`doom` abre o Doom clássico no monitor avançado e no computador, se o dono do servidor ligar (segundo jar, `nexus-doom.jar`, e um WAD, como o Freedoom). Setas andam, Ctrl ou F atira, Backspace abre o menu, Q segurado sai. Instalação e teclas em [`relay/README.md`](relay/README.md#doom).

## Jogadores

Com o jar como mod no servidor, um programa pode saber quem está online, quem está perto e quem está com a tela daquele computador aberta (só nome e uuid, somente leitura). Vem ligado; `players.enabled=false` desliga. Detalhes em [`relay/README.md`](relay/README.md#jogadores-só-no-mod).

## Rede do jogo: o que é verificado

No rednet, o número de quem envia é declarado por quem envia, e qualquer computador com modem escuta e injeta mensagens. Por isso, por padrão, **nada que vem de um `pcN` é garantido**, e a barra mostra `[não verificado]`.

Com o `nexus-relay` como mod no servidor do jogo, o navegador passa a verificar a conexão quando você aprova um site da rede ("Entrar em pc1 como ...?"). Ele sorteia uma chave, que vai até o computador `pc1` dentro do desafio de um [bilhete de identidade](relay/README.md#bilhete-de-identidade): quem a entrega é o servidor do jogo, e ela nunca passa pelo rednet. Dali em diante cada pedido, resposta e quadro de WebSocket leva um contador e um HMAC-SHA256, e a barra mostra `[verificado]` nas páginas abertas depois.

O que fica garantido numa conexão verificada:

- o outro lado é mesmo o computador do endereço (só ele pode ler o bilhete);
- o servidor sabe quem estava na tela do seu computador quando você aprovou (`req.socket.player` no Node);
- mensagem alterada, forjada ou repetida é descartada.

O que **não** fica:

- **Sigilo**: tudo segue em claro; quem escuta lê.
- O que veio antes da aprovação, inclusive a própria página que pediu. Um computador no meio, naquele momento, pode entregar uma página falsa, que pede um bilhete (com o mesmo aviso) e o usa em nome dele. Recarregue depois de aprovar e confira o `[verificado]`.
- Disponibilidade: um intruso pode descartar mensagens ou derrubar a verificação. A conexão cai, e o que vier depois aparece como `[não verificado]`.
- O servidor continua aceitando quem não se verifica (sem o mod, ou antes de aprovar), sem `req.socket.player`. Um programa que dependa da identidade tem de exigir esse campo.
- A chave vale até o navegador fechar: quem usar o computador com ele aberto fala por você. Qualquer programa nos dois computadores consegue lê-la, e o dono do servidor do jogo também.
- Só o navegador verifica; scripts de `node` como clientes e o NexusNet seguem como antes.

Sem o mod em um dos lados, tudo funciona como antes, sempre como não verificado. Custo medido no Cobalt: 0,4 ms por mensagem pequena, 9 ms por pedaço de 8 KB.

## Pasta compartilhada

O [NexusNet](nexusnet/README.md) mantém uma pasta `/shared` igual em todos os computadores da base, por modem, e se atualiza sozinho. Abra pelo botão **NexusNet** da página inicial: um PC vira o LAB e os outros o encontram.

## Nomes na rede do jogo (nome.local)

Um computador que hospeda um site pode ter um nome: `http://zap.local`, `ws://zap.local` ou só `zap.local` na barra. A porta registrada vale quando o endereço não traz porta. A barra, a origem (cookies, localStorage, CORS) e o cabeçalho `Host` mostram o nome. A página `local/rede` lista os sites `.local` no ar.

```js
server.listen({ port: 80, name: 'zap' })              // falha com EEXIST se o nome for de outro
const { dns } = require('craftos')
await dns.register('zap', 80)                          // 'zap.local'
await dns.lookup('zap')                                // { name: 'zap.local', id: 4, port: 80, host: 'pc4' }
await dns.list()                                       // os mesmos campos, com up (no ar)
await dns.unregister('zap')                            // solta o nome
require('dns').lookup('zap.local', (e, address) => {}) // 'pc4'; também resolve4 e dns.promises
```

Nome: `a-z`, `0-9` e `-`, até 32, sem diferenciar maiúsculas; `pcN` e `localhost` são reservados.

- **Com o `nexus-relay` como mod**: um registro só, no servidor do jogo. O número do computador vem do jogo, então ninguém registra em nome de outro. O nome é de quem registrou primeiro; fechar o programa ou desligar o computador só o marca fora do ar. Ele é solto com `unregister`, ou depois de 30 dias fora do ar. Até 8 nomes por computador e 512 no servidor.
- **Sem o mod**: cada consulta pergunta na rede (rednet) e quem hospeda responde; o nome só existe enquanto o programa roda. **Nesse modo o nome pode ser forjado**: qualquer computador pode responder por ele. Se dois respondem, vale o que este computador já conhecia e o usuário é avisado; se só o impostor responde, é ele que abre (com aviso de troca, se o nome já era conhecido).

Nos dois modos o rednet não é cifrado. Os dados guardados pela página (cookies, localStorage) são do nome: quem passar a ser o dono do nome os recebe.

## Node

`node arquivo.js [args]`, `node -e "código"` ou só `node` (REPL; `.exit` sai, Ctrl+T encerra) rodam JavaScript no computador, sem DOM. O motor é o mesmo do navegador.

- `req.socket.player` (`{uuid, name}`) num servidor, quando a conexão foi [verificada](#rede-do-jogo-o-que-é-verificado); senão `undefined`.
- `require` e `import`, `node_modules` e `package.json` (só `main` e `type`), módulos `events`, `path`, `fs`, `util`, `assert`, `url`, `querystring`, `os`, `timers`, `process`, `buffer`, `http`/`https` e `fetch`.
- O CC: Tweaked não escuta TCP. `server.listen(8080)` atende pela rede do jogo (modem com ou sem fio): o endereço é `http://pcN:8080/`, com N = id do computador, e o navegador Nexus abre esse endereço. `localhost` funciona sem modem. Corpo de até 256 KB.
- WebSocket: `WebSocket` global (no Node e nas páginas) e `require('ws')` com `new WebSocketServer({server})` ou `{port}`. Em `ws://pcN:porta` vai pela rede do jogo, em ordem, com reenvio, ping e queda detectada; na internet usa o `http.websocket` do CraftOS. Mensagem de até 256 KB; um servidor aceita até 16 conexões de cada computador e 64 no total.
- Hardware: `require('craftos')` é uma ponte para todas as APIs Lua do computador (`peripheral`, `redstone`, `term`, `turtle`, `rednet`, `gps`, `os`, `settings`, `textutils`, `window`, `http`, `shell` e as demais). O que o computador não tem fica `undefined`.
  - Valores: `nil` é `undefined`; sequência é Array (tabela vazia vira `[]`); outra tabela é objeto; `Buffer` vira string de bytes; vários retornos viram Array; erro Lua vira `Error`; `false, "motivo"` devolve `false` e o motivo fica em `craftos.lastError`.
  - Devolvem Promise: `turtle.*`, `commands.*`, `peripheral.call`, os métodos de periféricos (menos monitores, que são síncronos), `sleep`, `read`, `os.sleep`, `os.run`, `os.pullEvent`, `shell.run`, `gps.locate`, `rednet.receive`, `rednet.lookup`, `http.get/post` e as escritas lentas de `textutils`. O resto é síncrono.
  - `peripheral.find(tipo)` devolve o primeiro ou `undefined`; `findAll(tipo)` devolve Array. `craftos.speaker`, `monitor`, `printer`, `drive` e `modem` são atalhos.
  - Eventos do jogo: `craftos.on('redstone', f)`, `on('monitor_touch', f)`, `await craftos.once('modem_message')` (devolve os argumentos em Array). Ter ouvinte mantém o programa vivo.
- Jogadores (só com o `nexus-relay` como mod no servidor): `const {players} = require('craftos')`; `await players.list()`, `players.using()` (quem está com a tela deste computador aberta), `players.near(8)` (até 32 blocos, com distância) e `players.on('join'|'leave'|'using', p => …)`. Sem o mod, o erro tem `code` `ENOPLAYERS`.
- Público (fora do jogo): `server.listen(3000, {public: true}, () => console.log(server.publicUrl))` pede um endereço ao túnel (`nexus/tunnel.lua`, com o `nexus-relay`). Sem `public: true` o servidor só existe na rede do jogo. Falha do túnel vira o evento `error` com `code` `ETUNNEL`. WebSocket pelo endereço público ainda não existe: responde 426.
- Fora: `net`/`tls`, `child_process`, `cluster`, streams completos, `npm install`, WebAssembly, `import ... with {}`.

## Desenvolver

- `src/`: cópia exata do que vai para o computador. `nexus.lua` abre `nexus/web.lua`; o motor fica em `nexus/engine/`.
- `test/run.sh`: testes no PC com LuaJIT, usando um simulador do CraftOS.
- `relay/`: o `nexus-relay.jar` em Java 21. `relay/test.sh` compila e testa. Uma tag `v*` faz o CI publicar a release com o jar.
- `luajit test/shots.lua neotrip.ai 79 38 20`: fotografa a página em `test/out/`.
- Arquivo novo em `src/` precisa entrar em `src/files.txt`, de onde o `install.lua` tira a lista (o teste avisa).

## Publicar uma versão

A página inicial compara o número de `src/nexus/version.lua` publicado no `main` com o instalado; se for maior, mostra o botão "Atualizar".

1. Suba o número em `src/nexus/version.lua` (o arquivo é só `return N`).
2. Gere a lista: `cd src && find . -type f ! -name files.txt | sed 's|^\./||' | LC_ALL=C sort > files.txt`
3. Rode `test/run.sh`.
4. Faça o commit e o push.

O GitHub pode levar alguns minutos para servir os arquivos novos.
