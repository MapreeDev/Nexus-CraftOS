# NexusNet

Pasta `/shared` igual em todos os computadores da base, sincronizada por modem. Independente do navegador Nexus.

## Instalar

Encoste um modem no computador (Ender Modem não tem limite de distância) e rode:

```
wget run https://raw.githubusercontent.com/MapreeDev/Nexus-CraftOS/main/nexusnet/install.lua
```

Responda `s` no PC principal e `n` nos outros. Rede e senha iguais em todos; nome diferente em cada um. O programa vai para `/server/nexusnet.lua` e liga sozinho com o computador. O `startup.lua` que já existia continua rodando, como `/startup-antigo.lua` (original em `/startup.bak`).

Para não digitar em cada PC, rode `/server/nexusnet disk` com um disquete no drive e reinicie os outros com ele. A senha da rede fica gravada no disquete.

## Usar

- Tudo em `/shared` aparece nos outros PCs em poucos segundos. Apagar também vale para todos.
- Se dois PCs editam o mesmo arquivo, uma das versões fica ao lado, com final `.conflito`.
- `/server/nexusnet sync` mostra na hora o que falhou; o histórico fica em `/nexusnet.log`.
- Pastas vazias não são sincronizadas. A senha trafega sem criptografia: evita engano, não invasão.
- Em programas: `local net = require("/server/nexusnet").connect()`, com `net:set`, `net:get`, `net:send` e `net:receive`.

## Publicar uma versão

Aumente `VERSION` em `nexusnet.lua` e faça o push na `main`. O PC principal busca a cada 5 minutos e repassa aos outros por modem. Uma versão incompleta ou que não abre é recusada, e a anterior continua.
