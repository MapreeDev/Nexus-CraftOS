# nexus-relay

Converte vídeo para o Nexus: quadros de células (16 cores) e DFPWM, direto do vídeo original, sem arquivo intermediário. Um jar só, dois usos.

## Instalar

Servidor NeoForge 1.21.1 com CC: Tweaked: baixe `nexus-relay.jar` da release, coloque em `mods/`, reinicie. Pronto.

Sem mod: `java -Xmx320m -jar nexus-relay.jar [porta] [endereço]` e `set nexus.tv http://...` no computador.

Na primeira vez o jar descompacta as bibliotecas em `nexus-relay-cache/` (cerca de 120 MB), na pasta de onde o Java foi iniciado.

Plataformas: Linux x86_64 (glibc; não funciona em imagens Alpine), Windows x86_64 e macOS arm64.

## No computador do jogo (mod)

O global `nexus_relay` atende os mesmos pedidos do HTTP, sem rede e sem mexer em `http.rules`:

```lua
local id = nexus_relay.request("/ok")
local _, n, status, body = os.pullEvent("nexus_relay_response")
```

Pedidos: `/ok`, `/home`, `/search?q=`, `/open?v=ID&s=LxA,...&t=s` (YouTube), `/open?u=URL&r=PAGINA&s=...&t=s` (vídeo de um site), `/c/<sid>/<n>`, `/close/<sid>`; vídeo do disco: `/up?size=N`, `/up/<id>?at=POSIÇÃO` (o pedaço vai como segundo argumento; por HTTP, no corpo de um POST) e `/open?f=<id>&s=...`. No máximo 8 pedidos em andamento por computador e 4 vídeos ao mesmo tempo no servidor.

## Vídeos de outros sites

Arquivo (MP4 H.264+AAC, WebM, TS...) ou HLS (`.m3u8`: lista mestre, segmentos TS e fMP4, som separado, AES-128 com chave por URL). Lê em fluxo: só o que falta para tocar, a partir do ponto pedido.

HLS ao vivo (lista sem `#EXT-X-ENDLIST`): entra nos três últimos segmentos, relê a lista e acompanha a borda; o player mostra "ao vivo", sem tempo nem avanço, e voltar de uma pausa vai para a borda. Termina no `ENDLIST`, depois de 20 s (ou 3 segmentos) sem novidade, ou em 6 horas.

DASH (`.mpd`): one period, with `SegmentTemplate` (`$Number$` or `$Time$`, with or without `SegmentTimeline`), `SegmentList` or one file per `BaseURL`, audio in a separate set. Not supported: DRM (`ContentProtection`), live (`type="dynamic"`), several periods. The manifest is parsed with DTDs disabled and capped at 2 MB and 5000 segments.

The browser also offers "Tocar vídeo" for media addresses the page requests by itself (fetch/XHR) and for addresses written in an iframe player's scripts. When nothing is written down, the player page is opened (with the embedding page as referer) so its scripts run. DRM, captchas, logins and site blocks are not worked around.

Quem escolhe o endereço é o jogador, então toda a rede passa pelo `Net.java` (o FFmpeg não abre conexão nem arquivo): só `http`/`https`; o nome é resolvido uma vez, todos os IPs têm de ser públicos (nada de loopback, rede privada, link-local, metadados de nuvem, IPv6 equivalente) e a conexão vai para o IP conferido; cada redirecionamento, segmento, chave e trecho inicial passa pela mesma regra. Tetos: 5 redirecionamentos, 30 s para abrir, 2 GB, 6 horas, 1080p, lista de 2 MB.

Não toca: DRM (SAMPLE-AES, Widevine, FairPlay, MP4 cifrado), o que exige login, captcha ou verificação de robô, e player que monta o vídeo por script (MSE). Nada disso é contornado.

A conversão roda num processo Java filho, criado no primeiro pedido: `-Xmx320m`, prioridade baixa, sai após 5 minutos parado e junto com o servidor (a entrada dele fecha).

## Vídeo do disco do computador

No explorador de arquivos, tocar num MP4, WebM, MOV, MKV ou M4V manda o arquivo ao relay em pedaços de 64 KB e toca como qualquer outro. Até 8 MB por arquivo; o relay guarda na memória no máximo 4 envios e 16 MB ao todo (o usado há mais tempo sai para o novo entrar) por até 5 minutos parado, e o computador manda de novo se precisar. Só arquivo que o FFmpeg reconhece como vídeo: listas (`.m3u8`, concat) enviadas assim são recusadas, sem abrir nada na rede nem no disco do servidor.

## Túnel: servidor do jogo aberto para fora

Um programa no computador publica um servidor HTTP num endereço público (`src/nexus/tunnel.lua`, usado pelo `http` do Node do Nexus). O computador pergunta ao relay pelo próximo pedido e responde; nada entra na rede do servidor do jogo.

**Vem desligado.** Quem liga é o dono do servidor, em `config/nexus-relay.properties` (na pasta de onde o Java foi iniciado), e reinicia:

```properties
tunnel.enabled=true
# cloudflared instalado por você (o relay não baixa nada)
tunnel.cloudflared=/usr/local/bin/cloudflared
# tetos (valores padrão)
tunnel.per-computer=2
tunnel.total=8
tunnel.max-body=262144
tunnel.rps=20
```

- **Túnel rápido** (o de cima): sem conta Cloudflare. Cada túnel tem uma porta própria em 127.0.0.1, um processo `cloudflared` e um endereço aleatório `https://...trycloudflare.com`, que muda a cada abertura. É para teste: sem garantia de disponibilidade, no máximo 200 pedidos em andamento, sem SSE ([documentação](https://developers.cloudflare.com/tunnel/get-started/quick-tunnels/)). O relay passa ao `cloudflared` um arquivo de configuração próprio, para as rotas do seu `config.yml` nunca valerem ali.
- **Endereço fixo**: se você já tem um túnel ou proxy seu, aponte-o para `127.0.0.1:8792` e configure `tunnel.url=https://tun.exemplo.com` (cada servidor ganha um caminho, `/a1b2c3d4e5f6/`) ou `tunnel.url=https://*.exemplo.com` (um subdomínio cada; melhor para páginas com links absolutos). `tunnel.port` troca a porta. Aqui o relay não inicia processo nenhum.

**Riscos.** Qualquer pessoa com o endereço acessa o que o programa do jogador responder: não há senha. O tráfego passa pelo IP e pela conta do dono do servidor, que responde por ele, e o conteúdo é dos jogadores. O log registra qual computador (id) abriu e fechou cada endereço. Sem o mod, o id é o que o computador declara, e quem alcança a porta do relay pode abrir túneis: deixe-a interna.

**Limites.** Um pedido espera até 30 s (504); 16 ao mesmo tempo por túnel e `tunnel.rps` por segundo (429); corpo até `tunnel.max-body`, na ida e na volta (413 e 502); 100 cabeçalhos ou 16 KB (431). Só HTTP simples: sem WebSocket, e a resposta vai inteira, sem streaming. O túnel fecha com `close()`, quando o computador é desligado (mod) ou cerca de 40 s depois que o programa para de atender (502 no endereço fixo; no rápido, o erro é da própria Cloudflare).

**Desligar:** tire `tunnel.enabled=true` e reinicie. Parar o relay ou o servidor encerra os processos `cloudflared`.

## Doom

`doom` no computador abre o Doom clássico no monitor avançado e no próprio computador, com som se houver alto-falante. O jogo roda no servidor, num processo Java por computador, com um segundo jar (`nexus-doom.jar`); o computador só recebe as letras que mudaram e manda as teclas.

**Vem desligado.** O dono do servidor baixa `nexus-doom.jar` da release, põe um arquivo de jogo (WAD) onde quiser e configura `config/nexus-relay.properties` (o mesmo do túnel), depois reinicia:

```properties
doom.enabled=true
# fora da pasta mods: não é um mod
doom.jar=/srv/minecraft/nexus-doom.jar
doom.wad=/srv/minecraft/freedoom1.wad
# valores padrão: partidas ao mesmo tempo e heap de cada uma, em MB
doom.sessions=2
doom.memory=96
```

WAD: o relay não baixa nada. Use o [Freedoom](https://github.com/freedoom/freedoom/releases/tag/v0.13.0) (livre, BSD; `freedoom-0.13.0.zip`, arquivo `freedoom1.wad`) ou o seu Doom (registrado ou shareware).

| tecla | ação |
|---|---|
| setas, W S | andar e virar (nos menus, escolher) |
| A D | andar de lado |
| Ctrl ou F | atirar |
| espaço ou E | usar (portas) |
| Shift | correr |
| 1 a 7 | armas |
| Enter, Y, N | confirmar |
| Backspace | menu (o CC: Tweaked não entrega o Esc: ele fecha a tela do computador) |
| Tab | mapa |
| M | desligar e religar a música |
| Q segurado, ou Ctrl+T | sair |

Com o Ctrl apertado, prefira as setas: segurar Ctrl+S desliga o computador e Ctrl+R reinicia (é do CC: Tweaked). No monitor, o toque vale por área, numa grade de 3x3: Esc, frente, Enter; virar, atirar, virar; usar, trás, próxima arma.

A imagem sai em 4:3 (num monitor de 164x52, 104x52 letras), com 15 cores da cena mais o preto, até 20 quadros por segundo. Em telas com menos de 30 linhas (a do computador, 51x19), onde o placar e os menus da imagem não se leem, o placar vira uma linha de texto (vida, armadura, munição) no lugar da barra, e o menu aparece escrito por cima da imagem (aí são 14 cores da cena, o branco e o preto). Tem os efeitos sonoros e a música (MIDI ou MUS do WAD, tocada com os instrumentos `GENMIDI` dele por um sintetizador FM próprio em Java, aproximação da placa AdLib); o volume de cada um também muda no menu do jogo. A partida fecha quando o programa sai, o computador é desligado ou fica 15 s sem pedir quadro; uma por computador, e um computador não vê nem controla a de outro (sem o mod, o id é o que o computador declara).

**Jogo salvo** (só com o mod): fica na pasta `nexus-relay-doom-saves/NOME_DO_WAD/ID_DO_COMPUTADOR/`, onde o Java foi iniciado, e volta depois de fechar e de reiniciar o servidor. O id é o que o servidor do jogo informa; pelo HTTP, sem o mod, o id é só o que o computador declara, então nada é guardado nem lido. São os 6 espaços do menu, até 1 MiB cada, gravados inteiros ou nada, para no máximo 128 computadores (depois disso o log avisa e o jogo daquele computador dura só a partida). O nome vem preenchido com o mapa (o teclado mapeado não escreve): no menu, Salvar, escolha o espaço e aperte Enter duas vezes. Ids recomeçam num mundo novo: apague a pasta se trocar de mundo.

Medido com Freedoom 0.13.0 na E1M1, monitor 164x52 e computador ao mesmo tempo, com música: cerca de 30% de um núcleo (a síntese sozinha, menos de 1%), cerca de 240 MB de memória do processo (`doom.memory=64` também funciona), 21 quadros por segundo girando, 20 a 50 ms da tecla ao quadro na mesma máquina.

**Por que um jar à parte:** um erro ou estouro de memória do jogo não derruba o servidor, e o mod não cresce para quem não usa. O motor é o [doomgeneric](https://github.com/ozkl/doomgeneric) (código do Doom, GPL) compilado para WebAssembly e rodado pelo [Chicory](https://github.com/dylibso/chicory) (Java puro, Apache-2.0): sem código nativo e sem AWT. O código dele não está neste repositório: `doom/build.sh` baixa as versões fixadas em `doom/deps.txt` (conferindo o SHA-256), junta a adaptação de `doom/c` e `doom/java` (GPL-3.0-or-later, `doom/LICENSE`) e gera `doom/build/nexus-doom.jar` e `nexus-doom-sources.jar`, os dois publicados na release. Precisa de Linux x86_64 (o compilador wasi-sdk, cerca de 200 MB); o jar gerado roda em qualquer plataforma.

## DNS da rede do jogo (só no mod)

Global `nexus_dns`, um registro para o servidor inteiro (o Nexus usa em `nome.local`):

- `register(nome, porta)`, `unregister(nome)`, `down(nome)` (fora do ar, mantendo a posse), `lookup(nome)`, `list()`.
- Recusa: `nil, código, motivo` (`EINVAL`, `EEXIST`, `EACCES`, `ENOSPC`, `ENOTFOUND`).
- O dono é o id do computador que chamou, dado pelo jogo. Computador desligado fica fora do ar.
- Guardado em `nexus-relay-dns.txt`, na pasta do servidor (não no mundo: apague ao trocar de mundo, porque os ids recomeçam).
- Limites: 8 nomes por computador, 512 no total; nome fora do ar há 30 dias é solto.

## Jogadores (só no mod)

Com o jar na pasta `mods`, `src/nexus/players.lua` mostra quem está no jogo. Somente leitura:

| chamada | devolve |
|---|---|
| `list()` | `{uuid, name}` de quem está online |
| `using()` | `{uuid, name}` de quem está com a tela **deste** computador aberta agora |
| `near(r)` | `{uuid, name, distance}` a até `r` blocos (máximo 32), no mesmo mundo, sem espectadores |

Eventos no computador que carregou o módulo: `nexus_player_join`, `nexus_player_leave` e `nexus_player_using` (abriu a tela), com uuid e nome. Posição, inventário e IP nunca saem do servidor.

Quem responde é o servidor, então um programa não se faz passar por outro jogador. Dois cuidados: se `using()` trouxer mais de um nome, não há como saber qual deles digitou; e eventos podem ser forjados pelo próprio programa do computador (`os.queueEvent`), então confira com `using()`. Vários computadores juntos conseguem estimar a posição de alguém pelas distâncias de `near()`. Toque em monitor não diz quem tocou.

### Bilhete de identidade

Para um programa servidor em outro computador saber quem é o jogador sem senha e sem confiar no cliente:

1. O servidor manda ao cliente um **desafio** novo (até 64 caracteres).
2. No cliente, `players.ticket(idServidor, desafio)` devolve um bilhete, só se exatamente um jogador estiver com a tela aberta.
3. O cliente entrega o bilhete ao servidor, que chama `players.redeem(bilhete)` e recebe `{uuid, name, from, challenge}`.
4. O servidor confere `challenge`, atribui a ação a `uuid`/`from` e responde para `from`.

`uuid` e `from` vêm do servidor do jogo. O remetente do `rednet` não serve para conferir nada: quem envia declara o número que quiser e qualquer um escuta o canal, inclusive um bilhete em trânsito. Para o bilhete valer só para uma mensagem, o cliente pode usar como `desafio` um resumo (até 64 caracteres) dela, que o servidor recalcula.

O bilhete tem 128 bits aleatórios, vale 60 s e uma única vez, só no computador `idServidor`; há no máximo 4 pendentes por computador cliente e 256 no total, só na memória.

**O que ele não prova.** Ele diz que o jogador estava com a tela do computador `from` aberta. O programa que roda ali pode pedir bilhete em nome de quem abrir a tela e usá-lo por conta própria: quem usa o computador de outra pessoa confia nele. Um app que precise de mais deve mostrar o `from` e pedir confirmação.

**Vem ligado.** Para desligar: `players.enabled=false` em `config/nexus-relay.properties` e reiniciar.

Não há API pública do CC: Tweaked para saber quem está com a tela aberta: o mod lê o interior dele e do Minecraft por reflexão (`PlayersApi.java`, testado contra o CC: Tweaked 1.120.0 só com classes de mentira). Se uma versão nova mudar isso, as chamadas devolvem `nil` e o motivo, nunca outro jogador.

## Decisões

**Decodificação: FFmpeg nativo (bytedeco, LGPL), embutido.** Teste num núcleo, clipe H.264 640x360 de 24 quadros/s:

| | só decodificar | observação |
|---|---|---|
| JCodec 0.2.5 (Java puro) | 118 q/s (main), 167 q/s (baseline) | sem AAC, sem o `.avi` do Elephants Dream |
| FFmpeg | ~3000 q/s | todos os formatos usados |

Conversão completa (decodificar, reduzir, montar as células, DFPWM), num núcleo, clipe 360p de 52 s:

| telas (células) | vezes o tempo real | CPU de um núcleo ao tocar | pico de memória |
|---|---|---|---|
| 51x17 | 21x | 4% | 180 MB |
| 57x22 e 51x17 | 18x | 6% | 190 MB |
| 164x81 e 51x17 | 6,9x | 14% | 285 MB |

No servidor de teste, o processo filho ficou em cerca de 250 MB.

Usam-se as bibliotecas do FFmpeg (`avformat`, `avcodec`, `swscale`, `swresample`), não o programa `ffmpeg` do bytedeco: ele exige `avdevice`, que depende de X11, ALSA e PulseAudio, ausentes em servidores.

**Tamanho: 70 MB.** Quase tudo são os nativos das três plataformas (17 a 22 MB cada). Tirar o macOS deixaria em 53 MB.

**YouTube: NewPipeExtractor.** Se o YouTube pedir verificação de robô, o erro aparece em português e nada é contornado (sem cookies, proxy ou troca de identidade). O NewPipeExtractor conversa com o YouTube do jeito dele, como o aplicativo NewPipe. Quando o YouTube mudar, atualize a versão em `deps.txt`.

**Imagem e som iguais aos de `video/server.py`:** com a mesma paleta, as células saem idênticas byte a byte, e o DFPWM é idêntico ao do FFmpeg. A paleta é própria (corte mediano + k-médias) e, no clipe de teste, erra menos que a do Pillow (3,73 contra 4,19 de diferença média por canal).

## Licenças

Como o NewPipeExtractor é GPL-3.0, o `nexus-relay.jar` é distribuído sob **GPL-3.0-or-later** (`LICENSE`). O código desta pasta vale sob a mesma licença.

| dependência | licença |
|---|---|
| NewPipeExtractor | GPL-3.0-or-later |
| FFmpeg 7.1 (build LGPL do bytedeco) | LGPL-3.0 |
| JavaCPP e presets do FFmpeg | Apache-2.0 (escolhida entre as opções) |
| Kotlin stdlib | Apache-2.0 |
| nanojson | MIT ou Apache-2.0 |
| jsoup | MIT |
| Rhino | MPL-2.0 |
| protobuf-javalite | BSD-3-Clause |

Os filmes livres são da Blender Foundation (CC BY).

## Desenvolver

- `doom/build.sh [versão]`: o jar do Doom (acima). Os testes usam um Doom falso e não precisam dele nem de WAD. Para ver o que o monitor mostraria com o jogo de verdade: relay rodando com o Doom ligado e, na raiz, `mkdir -p test/out && luajit test/doom_e2e.lua http://127.0.0.1:8791 fotos` (PNGs em `test/out`).
- `./build.sh [versão]`: baixa as dependências de `deps.txt` (conferindo o SHA-256) e gera `build/nexus-relay.jar`. Sem Gradle.
- `./test.sh`: compila e testa; com LuaJIT instalado, roda também o navegador contra um relay e um servidor de mídia locais (`test/e2e.lua`).
- `luajit test/tv.lua play` (na raiz, com o relay rodando na porta 8791): o player do Nexus contra o relay. O site da Blender responde 429 se os testes forem repetidos em sequência; espere um minuto.
