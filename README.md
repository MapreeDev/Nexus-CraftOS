# Nexus-CraftOS

Navegador de internet para computadores do CC: Tweaked (CraftOS), com motor próprio de HTML e CSS em Lua. Mostra páginas com cores, colunas, títulos grandes e fotos (JPEG, PNG e SVG), no computador e nos monitores ligados a ele.

## Instalar

No computador do jogo:

```
wget run https://raw.githubusercontent.com/MapreeDev/Nexus-CraftOS/main/install.lua
```

Depois digite `nexus`, ou `nexus neotrip.ai`. Quando sai versão nova, a página inicial mostra o botão "Atualizar"; rodar o instalador de novo também atualiza. Ocupa cerca de 200 KB e precisa de computador avançado para ter cores.

## Usar

| Ação | Como |
|---|---|
| Abrir site ou buscar | toque na barra de cima, escreva e aperte Enter (o endereço vem selecionado; setas para editar) |
| Voltar, avançar, recarregar | `<` `>` `R` |
| Rolar | roda do mouse, setas, Page Up/Down, `^` `v` |
| Buscar vídeo | `yt nome do vídeo` |
| Escrever num campo | toque nele e digite no teclado do computador; Tab e Shift+Tab trocam de campo, Ctrl+U limpa, Enter envia |
| Sair | Ctrl+T |

Com monitor avançado, o site aparece nele e no computador, cada um com o seu desenho. Monitores podem ser ligados ou retirados com o navegador aberto.

JavaScript básico: scripts simples funcionam; sites que dependem de módulos ou de frameworks grandes ainda aparecem incompletos.
Formulários são enviados por GET ou POST; cookies ficam só na memória, até fechar o navegador. Não envia arquivos.

## Vídeo com som

O CraftOS não decodifica vídeo, então o `nexus-relay.jar` converte antes. Sem ele o Nexus continua funcionando: um vídeo do YouTube mostra a capa e o título.

Baixe o jar na [página de releases](https://github.com/MapreeDev/Nexus-CraftOS/releases/latest) e use de um dos dois jeitos:

- **No servidor** (NeoForge 1.21.1 com CC: Tweaked): coloque o jar na pasta `mods` e reinicie. Nada de `set` nem de regra HTTP; quem joga não precisa do mod.
- **Fora do jogo** (Java 21): `java -Xmx320m -jar nexus-relay.jar [porta] [endereço]` (padrão: 8791 em 127.0.0.1) e, no computador, `set nexus.tv http://endereco-do-servico:8791`. O serviço não tem senha: deixe-o numa rede interna e libere só ele no `computercraft-server.toml`, antes da regra `$private`.

Para ter som, encoste um speaker no computador. O YouTube pode recusar vídeos; os filmes livres da página inicial não dependem dele. Detalhes, medições e licenças em [`relay/README.md`](relay/README.md).

## Servidor acessível de fora

Um computador pode publicar um servidor HTTP na internet pelo `nexus-relay.jar` e pelo `cloudflared` instalado no servidor do jogo. Vem **desligado**: o dono liga com `tunnel.enabled=true` em `config/nexus-relay.properties` e desliga apagando a linha. Qualquer pessoa com o endereço acessa, sem senha. Configuração, limites e riscos em [`relay/README.md`](relay/README.md#túnel-servidor-do-jogo-aberto-para-fora).

## Jogadores

Com o jar como mod no servidor, um programa pode saber quem está online, quem está perto e quem está com a tela daquele computador aberta (só nome e uuid, somente leitura). Vem ligado; `players.enabled=false` desliga. Detalhes em [`relay/README.md`](relay/README.md#jogadores-só-no-mod).

## Pasta compartilhada

O [NexusNet](nexusnet/README.md) mantém uma pasta `/shared` igual em todos os computadores da base, por modem, e se atualiza sozinho. Abra pelo botão **NexusNet** da página inicial: um PC vira o LAB e os outros o encontram.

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
