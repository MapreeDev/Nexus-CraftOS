# Zap

Mensageiro para os jogadores do servidor: conversa direta e em grupo, não lidas, enviado/entregue/lido, "digitando", recado para quem está fora, toque de chamada com conversa ao vivo (letra a letra). Não há voz: o CC: Tweaked não capta microfone.

## Usar

No computador do servidor (com o mod `nexus-relay` no jogo): `node /zap/server.js [porta]` (padrão 80). Nos outros, abra `http://pcID:porta` no Nexus.

Para entrar, a página pede um código. Vá até o computador do servidor, abra a tela dele e leia o código que aparece. Ele vale 2 minutos, uma vez, e só sai quando há uma única pessoa com a tela aberta.

## O que a identidade garante, e o que não

Garante: o servidor nunca acredita no cliente. O nome vem de `players.using()` no próprio computador do servidor, onde o jogo confere quem está ali.

Não garante:
- O vínculo fica na página (até fechar o navegador). Quem usar aquele computador com ela aberta fala em seu nome.
- Quem você convencer (dando o código) entra como você.
- O rednet não é cifrado e o número do remetente pode ser forjado: um computador mal-intencionado na rede pode ler mensagens e o token.
- Quem abre o computador do servidor pode ler o histórico em `dados/`. Deixe-o protegido.
- Um computador insistente pode queimar códigos (5 erros) e atrapalhar quem tenta entrar.
- Código e token saem de `Math.random`, que não é gerador criptográfico.

Para dispensar a ida ao servidor, o contrato de jogadores precisaria de um bilhete conferido pelo mod: `players.ticket(idDoServidor, desafio)` no computador do cliente (só para quem está com a tela aberta, com o id tirado do endereço da página pelo navegador, nunca escolhido pela página) e `players.redeem(bilhete)` no servidor, devolvendo jogador e desafio, uso único. Isso não cifra o rednet.

## Limites

- Histórico: duas cópias alternadas de até 32 KB em `dados/`; as mensagens mais antigas saem primeiro, mesmo as não lidas.
- 500 letras por mensagem, 64 jogadores, 20 grupos, 24 conexões, 3 telas por jogador.

## O que o navegador e o Node precisam ter

- Navegador: `window.WebSocket`. O toque no speaker usa `window.nexus.note(instrumento, volume, tom)`; sem ele a chamada só pisca na tela.
- Node: `http`, `ws` (`WebSocketServer({server, maxPayload})`), `fs`, `path`, `events` e `require('craftos').players`.
