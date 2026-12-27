# Zap

Mensageiro para os jogadores do servidor: conversa direta e em grupo, não lidas, enviado/entregue/lido, "digitando", recado para quem está fora, toque de chamada com conversa ao vivo (letra a letra). Não há voz: o CC: Tweaked não capta microfone.

## Usar

No computador do servidor (com o mod `nexus-relay` no jogo): `zap` (ou `zap porta`; padrão 80). Na primeira vez ele baixa o Node e o Zap. Nos outros, abra `zap.local` no Nexus, ou use o botão "Zap" que a página inicial mostra quando há um servidor na porta 80, ou `http://pcID:porta`. O histórico fica em `/zap/dados/`.

O Zap registra o nome `zap.local` ao ligar. Se o nome já for de outro computador, ele avisa e segue por `http://pcID:porta`. Sem o mod, `zap.local` pode ser forjado por outro computador da rede.

## Entrar

- **Com bilhete** (mod com `players.ticket`/`redeem`): o navegador pergunta "Entrar em pc1 como Fulano?" e, aprovado, pronto. Só a tela do computador aceita, por clique.
- **Conexão verificada**: depois de aprovar, a página reconecta e o servidor passa a saber quem é pela própria [rede do jogo](../../README.md#rede-do-jogo-o-que-é-verificado), sem segredo guardado; os tokens antigos deixam de valer.
- **Com código** (sem bilhete ou recusado): abra a tela do computador do servidor e digite na página o código que aparece. Vale 2 minutos, uma vez, e só sai com uma única pessoa na tela.

## O que a identidade garante, e o que não

Garante: o servidor nunca acredita no cliente. O nome vem do jogo, pelo bilhete (preso ao computador de quem entra, ao computador do servidor e a um desafio de uso único), pela conexão verificada ou por `players.using()` no próprio computador do servidor. A página não escolhe o servidor do bilhete.

Não garante:
- O vínculo fica na página (até fechar o navegador). Quem usar aquele computador com ela aberta fala em seu nome.
- Sem o mod, quem responder por `zap.local` no seu lugar recebe o que a página guardou para esse nome, inclusive o token.
- O bilhete prova que você estava com a tela daquele computador, não que o programa dele é honesto.
- Quem você convencer (dando o código) entra como você.
- O rednet não é cifrado: quem escuta lê as mensagens. Numa conexão não verificada, o número do remetente também pode ser forjado, e o token pode ser copiado. Numa verificada não há token nem como forjar, mas o primeiro carregamento, antes da aprovação, não é verificado.
- Quem abre o computador do servidor pode ler o histórico em `dados/`. Deixe-o protegido.
- Um computador insistente pode queimar códigos (5 erros) e atrapalhar quem tenta entrar.
- Código e token saem de `Math.random`, que não é gerador criptográfico.

## Limites

- Histórico: duas cópias alternadas de até 32 KB em `dados/`, mais um anexo de até 8 KB com o que veio depois (assim cada mensagem não regrava tudo); as mensagens mais antigas saem primeiro, mesmo as não lidas.
- 500 letras por mensagem, 64 jogadores, 20 grupos, 24 conexões, 3 telas por jogador.

## O que o navegador e o Node precisam ter

- Navegador: `window.WebSocket` e `AudioContext` (o toque sai no speaker, depois de um toque na página; a tela pisca de qualquer jeito).
- Node: `http`, `ws`, `fs`, `path`, `events` e `require('craftos').players` (com `redeem` para o bilhete).
