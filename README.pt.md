# Nexus

[English](README.md) · **Português**

O Nexus é um navegador de internet para os computadores do [CC: Tweaked](https://tweaked.cc), o mod de computadores do Minecraft. Ele é feito em Lua e roda no computador do jogo.

É portátil: você instala num computador e usa. Existe também um mod de servidor, o relay. **O relay é opcional**, e uma placa de vídeo para ele também.

## O que dá para fazer

- Abrir sites de verdade, com cores, colunas, títulos grandes e fotos (JPEG, PNG, SVG, WebP).
- Ver no computador e nos monitores ao mesmo tempo. Cada tela ganha o seu desenho.
- Preencher formulários e entrar com login nos sites.
- Rodar páginas que usam JavaScript (nem todas funcionam).
- Abrir arquivos do computador e de disquetes.
- Visitar sites que outros computadores hospedam no jogo.
- Compartilhar uma pasta entre computadores ([NexusNet](nexusnet/README.md)).
- Rodar programas em JavaScript, parecido com o Node ([guia em inglês](docs/node.md)).
- Com o relay: ver vídeos com som, jogar Doom, conversar pelo [Zap](apps/zap/README.md).
- Rodar [serviços](docs/node.md#services) (um servidor de chat, seus scripts) em segundo plano com o Nexus aberto.

## Instalar

Você precisa de:

- um **computador avançado** (o dourado), para ter cores e mouse;
- a API HTTP ligada nas configurações do servidor.

Digite isto no computador do jogo:

```
wget run https://raw.githubusercontent.com/MapreeDev/Nexus-CraftOS/main/install.lua
```

O instalador pergunta até duas coisas:

1. **Idioma**: inglês ou português.
2. **Onde instalar**: neste computador ou num disco dentro de um leitor. Ele só pergunta quando há um leitor com disco ligado.

Um disquete comum é pequeno demais. Se instalar num disco maior, deixe o disco no leitor.

Para responder no próprio comando, acrescente `--lang pt` ou `--lang en`, e `--to computer` (computador) ou `--to disk` (disco). Com qualquer um deles, o instalador não pergunta nada.

### Espaço

Um computador costuma ter 1 MB. O Nexus ocupa cerca de 400 KB. O resto é baixado na primeira vez que você usa:

| Parte | Baixa quando | Tamanho (cerca de) |
|---|---|---|
| JavaScript | uma página tem scripts | 350 KB |
| Node | você roda `node` ou `zap` | 95 KB, mais o JavaScript |
| Zap | você roda `zap` | 36 KB |
| Placa de vídeo (WebGPU) | uma página usa | 36 KB |
| Fotos WebP | uma página tem uma | 33 KB |
| Doom | você abre o Doom | 12 KB |
| Player de vídeo | você abre um vídeo | 10 KB |
| Explorador de arquivos | você abre "Arquivos" | 10 KB |
| Verificação da rede do jogo | você aprova um site da rede do jogo | 3 KB |
| Textos em português | você escolhe português | 15 KB |

Quando o disco enche, o Nexus apaga as partes que nenhum programa ou serviço em execução usa, começando pelas usadas há mais tempo, e avisa o que liberou. Elas são baixadas de novo quando precisar. Seus arquivos e dados salvos ficam. Se faltar rede ou espaço, a tela avisa e nada fica pela metade.

### Atualizar

Quando sai versão nova, a página inicial mostra o botão **Atualizar**. `nexus update` baixa os arquivos mais recentes a qualquer hora, mesmo sem número de versão novo; rodar o comando de instalar de novo faz o mesmo. As partes que você já tem continuam.

## Primeiros passos

1. Digite `nexus` e aperte Enter. A página inicial abre.
2. Clique em **Buscar ou abrir um site** (ou só comece a digitar), escreva um endereço ou umas palavras e aperte Enter.
3. Clique nos links para seguir. Role com a roda do mouse.
4. Ponha um monitor avançado ao lado do computador se quiser uma tela maior. Toque nele para clicar.
5. Aperte **Ctrl+T** para sair.

Dá para ir direto a um site: `nexus tweaked.cc`.

O link **Idioma/Language**, no fim da página inicial, troca o idioma.

## Atalhos

| Para | Aperte |
|---|---|
| Escrever um endereço ou buscar | clique na barra de cima, ou só digite |
| Voltar / avançar | `<` `>` na barra, Backspace ou seta esquerda / direita |
| Recarregar | `R` na barra, ou F5 |
| Rolar | roda do mouse, setas para cima / baixo, Page Up / Down, Home / End |
| Zoom | Ctrl com `+`, `-` ou `0`, ou `-` `+` no pé da tela |
| Próximo campo / anterior | Tab / Shift+Tab |
| Limpar um campo | Ctrl+U |
| Enviar um formulário | Enter |
| Sair | Ctrl+T |

No player de vídeo: espaço pausa, setas esquerda / direita pulam 10 segundos, setas para cima / baixo mudam o volume, Backspace sai.

## O que digitar na barra de endereço

| Digite | Resultado |
|---|---|
| `tweaked.cc` | abre o site |
| quaisquer palavras | busca no DuckDuckGo |
| `yt gatos` | busca no YouTube (precisa do relay) |
| `sc lofi` | busca no SoundCloud (precisa do relay) |
| `play gatos` ou `play <endereço>` | abre o player de vídeo (precisa do relay) |
| `nexusnet` | página da pasta compartilhada |
| `local/dados` | o que os sites guardaram neste computador |
| `local/rede` | sites `.local` no ar no jogo |
| `nome.local`, `pc3:8080` | site hospedado por outro computador |
| `home` | página inicial |

## Com e sem o relay

| Sem o relay | O relay acrescenta |
|---|---|
| Sites, fotos, formulários, login, JavaScript | Vídeo com som: YouTube, SoundCloud, vídeos de sites, arquivos de vídeo do seu disco |
| Monitores, e a lista de todos os periféricos conectados | Doom (o dono do servidor liga) |
| Arquivos: páginas, texto, fotos, `.dfpwm`, `.bimg`, `.nfp` | Um endereço público na internet para um programa do seu computador (vem desligado) |
| Sites entre computadores, nomes `.local`, NexusNet, Node | Gráficos 3D (WebGPU), se ele também tiver placa de vídeo |

Algumas coisas só funcionam com o relay instalado **como mod** no servidor do jogo:

- nomes `.local` que ninguém consegue falsificar;
- saber qual jogador está no computador, e conexões verificadas;
- o [Zap](apps/zap/README.md), o mensageiro (ele usa isso para saber quem é você);
- jogos salvos do Doom.

## Para donos de servidor

1. Baixe o `nexus-relay.jar` na [página de releases](https://github.com/MapreeDev/Nexus-CraftOS/releases/latest).
2. Ponha na pasta `mods` de um servidor NeoForge 1.21.1 com CC: Tweaked.
3. Reinicie o servidor.

Quem joga não instala nada a mais. O relay também pode rodar fora do jogo. Opções, Doom, endereços públicos, placa de vídeo e segurança estão em [relay/README.md](relay/README.md) (em inglês).

## Vídeo e som

Encoste um speaker no computador para ouvir. Numa página com vídeo, o Nexus mostra um botão para tocar. Um arquivo de vídeo aberto em **Arquivos** pode ter até 8 MB.

### Atualizar todos os aparelhos de uma vez

Um computador, a central, atualiza o Nexus de todos os outros: computadores, celulares (pocket computers) e turtles.

1. Na central, abra **Aparelhos** e aperte **Usar este PC como central**. Ele reinicia. Deixe-o ligado, com um modem.
2. Em cada aparelho, uma vez: encoste um modem, rode `nexus update` e depois `nexus join`. Digite o código que aparece na central, em **Aparelhos**, ou aperte Enter para só permitir atualizações. Ele reinicia.
3. Daí em diante, aperte **Atualizar todos** em **Aparelhos** (ou rode `nexus update all` na central).

A página mostra o que aconteceu com cada aparelho. Um que estava desligado ou longe é atualizado assim que volta. Um Nexus aberto reabre sozinho, e os outros programas continuam rodando. `nexus leave` tira um aparelho.

A ordem só diz "atualize": os arquivos sempre vêm deste repositório. Isso não é protegido: quem tiver um modem no alcance pode fingir ser a central e fazer um aparelho baixar de novo o Nexus publicado.

### Abrir e renomear aparelhos pela central

Um aparelho que entrou com o código pode ser usado pela central: em **Aparelhos**, **abrir** mostra o terminal dele e **nome** troca o nome. O mesmo pelo terminal, por número ou nome:

```
nexus ssh 7
nexus name 7 Mina de ferro
```

Saia com `exit`, F10 ou o **[x]** da última linha. Ctrl+T fecha o programa que estiver rodando lá. O terminal remoto é um novo: a tela do aparelho não muda.

As mensagens são cifradas e assinadas, e cada aparelho tem a própria chave. Quem consegue usar a central consegue usar todos, então proteja esse computador e não mostre o código.

### Speakers em outros cômodos, sem cabo

O som de um vídeo também pode sair nos speakers de outros computadores.

1. Em cada cômodo, ponha um computador com o Nexus, um modem e um speaker. Abra **Som**, escreva um nome e aperte **Usar como speaker** (ou rode `nexus speaker`). Ele volta sozinho quando o computador liga.
2. No computador que toca os vídeos, abra **Som** e marque os speakers.

Todos tocam no mesmo instante. Um speaker que ficou sem som por causa de lag para e volta sozinho no ponto certo; se ouvir eco depois de voltar de longe, aperte **S** no player e todos recomeçam juntos.

Cada computador speaker repassa o som, então os cômodos longe são alcançados pelos que estão perto. Um speaker obedece a um computador por vez. Isso não é protegido: quem tiver um modem no alcance pode ouvir ou fingir ser o seu computador.

## Seus dados guardados

O Nexus guarda no arquivo `/.nexus-dados` os logins que você pediu para "lembrar".

**Quem usa este computador, ou tem acesso aos arquivos do mundo, consegue ler.** Ele não é cifrado. Em computador compartilhado, não marque "lembrar" e apague os dados quando terminar (`local/dados`).

## Rede do jogo: o que é verificado

Os computadores conversam por modem (rednet). Qualquer um com modem pode escutar e se passar por outro computador. Por isso, um site de outro computador aparece como **não verificado**.

Com o relay como mod, o Nexus consegue conferir. Quando um site pede para você entrar e você aprova, as páginas dele abertas depois aparecem como **verificadas**: vêm mesmo daquele computador, e ninguém mudou no caminho.

Isso **não** esconde nada: os outros continuam podendo ler. A página vista antes de aprovar não foi conferida, então recarregue. A verificação vale até você fechar o navegador.

## Problemas e soluções

| Problema | O que fazer |
|---|---|
| O `wget` falha | Pergunte ao dono do servidor se a API HTTP está ligada. |
| "Falta espaço" | Apague arquivos que não usa, ou instale num disco maior. |
| Sem cores, o clique não funciona | Use computador avançado e monitor avançado. |
| O vídeo mostra só a capa e o título | O servidor não tem o relay. |
| Vídeo sem som | Encoste um speaker no computador. |
| Página vazia ou quebrada | Ela pode precisar de mais JavaScript do que o Nexus roda. Tente `set nexus.js false` antes do `nexus`. |
| A barra diz que o JavaScript é grande demais | Os scripts da página passam do limite (400 KB cada, 1,5 MB no total). |
| Doom ou endereço público dizem que estão desligados | O dono do servidor precisa ligar. |
| O Nexus está num disco e não abre | Ponha o disco de volta no leitor. |

Para ligar o JavaScript de novo: `set nexus.js true`.

## Limites honestos

- A tela tem **16 cores** por vez, e tudo é desenhado com letras. Fotos e páginas ficam grosseiras.
- **Alguns sites não abrem** ou aparecem incompletos: páginas muito grandes, sites feitos com muito JavaScript e sites que bloqueiam navegadores desconhecidos.
- **Sem DRM.** Vídeo protegido não toca. Vídeo atrás de login ou captcha também não. O Nexus não contorna bloqueio nenhum.
- O YouTube pode recusar um vídeo.
- Algumas faixas do SoundCloud são protegidas ou só para assinantes: essas não tocam.
- Formulários não enviam arquivos.
- O computador do jogo é lento. Páginas pesadas demoram.

## Para quem programa

Veja [CONTRIBUTING.md](CONTRIBUTING.md) (em inglês).

## Licença

O Nexus usa a licença AGPL-3.0-or-later ([LICENSE](LICENSE)). O código em `relay/`, incluindo o Doom, usa a GPL-3.0-or-later ([relay/LICENSE](relay/LICENSE)), porque depende de componentes GPL.
