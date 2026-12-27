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

Pedidos: `/ok`, `/home`, `/search?q=`, `/open?v=ID&s=LxA,...&t=s` (YouTube), `/open?u=URL&r=PAGINA&s=...&t=s` (vídeo de um site), `/c/<sid>/<n>`, `/close/<sid>`. No máximo 8 pedidos em andamento por computador e 4 vídeos ao mesmo tempo no servidor.

## Vídeos de outros sites

Arquivo (MP4 H.264+AAC, WebM, TS...) ou HLS (`.m3u8`: lista mestre, segmentos TS e fMP4, som separado, AES-128 com chave por URL). Lê em fluxo: só o que falta para tocar, a partir do ponto pedido.

Quem escolhe o endereço é o jogador, então toda a rede passa pelo `Net.java` (o FFmpeg não abre conexão nem arquivo): só `http`/`https`; o nome é resolvido uma vez, todos os IPs têm de ser públicos (nada de loopback, rede privada, link-local, metadados de nuvem, IPv6 equivalente) e a conexão vai para o IP conferido; cada redirecionamento, segmento, chave e trecho inicial passa pela mesma regra. Tetos: 5 redirecionamentos, 30 s para abrir, 2 GB, 6 horas, 1080p, lista de 2 MB.

Não toca: DRM (SAMPLE-AES, Widevine, FairPlay, MP4 cifrado), transmissão ao vivo, o que exige login, captcha ou verificação de robô, e player que monta o vídeo por script (MSE). Nada disso é contornado.

A conversão roda num processo Java filho, criado no primeiro pedido: `-Xmx320m`, prioridade baixa, sai após 5 minutos parado e junto com o servidor (a entrada dele fecha).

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

- `./build.sh [versão]`: baixa as dependências de `deps.txt` (conferindo o SHA-256) e gera `build/nexus-relay.jar`. Sem Gradle.
- `./test.sh`: compila e testa; com LuaJIT instalado, roda também o navegador contra um relay e um servidor de mídia locais (`test/e2e.lua`).
- `luajit test/tv.lua play` (na raiz, com o relay rodando na porta 8791): o player do Nexus contra o relay. O site da Blender responde 429 se os testes forem repetidos em sequência; espere um minuto.
