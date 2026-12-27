# NexusNet

Pasta `/shared` igual em todos os computadores da base, sincronizada por modem. Um computador é o LAB; os outros o encontram sozinhos.

## Instalar

Encoste um modem em cada computador (Ender Modem não tem limite de distância). No navegador, abra o Nexus e toque em **NexusNet**:

- em um computador, **Este PC é o LAB**;
- nos outros, **Criar o shared neste PC**.

O PC reinicia e a partir daí liga, sincroniza e se atualiza sozinho. Sem o navegador, o mesmo pelo terminal (`lab` ou `pc`):

```
wget run https://raw.githubusercontent.com/MapreeDev/Nexus-CraftOS/main/nexusnet/install.lua lab
```

O `startup.lua` que já existia continua rodando, como `/startup-antigo.lua` (original em `/startup.bak`). Só pode haver um LAB; para trocar, transforme o atual em PC comum e escolha outro.

## Usar

- Tudo em `/shared` aparece nos outros PCs em poucos segundos. Apagar também vale para todos.
- Se dois PCs editam o mesmo arquivo, uma das versões fica ao lado, com final `.conflito`.
- `/server/nexusnet sync` mostra na hora o que falhou; o histórico fica em `/nexusnet.log`.
- Pastas vazias não são sincronizadas.
- Em programas: `local net = require("/server/nexusnet").connect()`, com `net:set`, `net:get`, `net:send` e `net:receive`.

Não há senha: qualquer computador ao alcance do modem pode ler e alterar o `/shared`. Para usar rede própria e senha, rode `/server/nexusnet config` em todos e reinicie. A senha trafega sem criptografia: evita engano, não invasão.

## Publicar uma versão

Aumente `VERSION` em `nexusnet.lua`, rode `test/run.sh` e faça o push na `main`. O LAB verifica a cada 5 minutos e avisa os outros; cada PC baixa o programa do GitHub, nunca do LAB. Uma versão incompleta ou que não abre é recusada, e a anterior continua.
