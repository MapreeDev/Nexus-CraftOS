# Nexus-CraftOS

Navegador de internet para computadores do CC: Tweaked (CraftOS), com motor próprio de HTML e CSS em Lua. Mostra páginas com cores, colunas, títulos grandes e fotos (JPEG, PNG e SVG), no computador e nos monitores ligados a ele.

## Instalar

No computador do jogo:

```
wget run https://raw.githubusercontent.com/MapreeDev/Nexus-CraftOS/main/install.lua
```

Depois digite `nexus`, ou `nexus neotrip.ai`. Rodar o instalador de novo atualiza. Ocupa cerca de 200 KB e precisa de computador avançado para ter cores.

## Usar

| Ação | Como |
|---|---|
| Abrir site ou buscar | toque na barra de cima, escreva e aperte Enter |
| Voltar, avançar, recarregar | `<` `>` `R` |
| Rolar | roda do mouse, setas, Page Up/Down, `^` `v` |
| Buscar vídeo | `yt nome do vídeo` |
| Sair | Ctrl+T |

Com monitor avançado, o site aparece nele e no computador, cada um com o seu desenho. Monitores podem ser ligados ou retirados com o navegador aberto.

Não roda JavaScript: sites que dependem dele aparecem incompletos.

## Vídeo com som

O CraftOS não decodifica vídeo, então um serviço (`video/server.py`) converte antes. Ele precisa de Python 3.12, `yt-dlp[default]`, `numpy`, `pillow`, `ffmpeg` e um runtime JavaScript (Node ou Deno).

```
python3 video/server.py                           # porta 8791
set nexus.tv http://endereco-do-servico:8791      # no computador do jogo
```

O serviço não tem senha: deixe-o numa rede interna e libere só ele no `computercraft-server.toml`, antes da regra `$private`. Para ter som, encoste um speaker no computador. O YouTube pode recusar vídeos; os filmes livres da página inicial não dependem dele.

## Desenvolver

- `src/`: cópia exata do que vai para o computador. `nexus.lua` abre `nexus/web.lua`; o motor fica em `nexus/engine/`.
- `test/run.sh`: testes no PC com LuaJIT, usando um simulador do CraftOS.
- `luajit test/shots.lua neotrip.ai 79 38 20`: fotografa a página em `test/out/`.
- Arquivo novo em `src/` precisa entrar na lista do `install.lua` (o teste avisa).
